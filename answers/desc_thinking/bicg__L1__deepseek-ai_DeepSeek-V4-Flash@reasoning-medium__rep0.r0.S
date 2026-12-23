    .text
    .globl bicg
    .type bicg, @function
bicg:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # Load arguments into callee-saved registers
    mov %rdi, %r12              # m
    mov %rsi, %r13              # n
    mov %rdx, %r14              # A
    mov %rcx, %r15              # s
    # q is in r8, p is in r9 (caller-saved, but we won't call)
    # 7th argument (r) is at 48(%rsp) after five pushes
    mov 48(%rsp), %r10          # r

    # Zero all m elements of s
    cld
    xor %eax, %eax
    mov %r12, %rcx              # count = m
    mov %r15, %rdi              # dest = s
    rep stosq

    # Outer loop over rows i = 0 .. n-1
    xor %ebx, %ebx              # i = 0
.Louter:
    cmp %r13, %rbx
    jge .Lend

    # Compute A_row = A + i*m
    mov %rbx, %rax
    imul %r12, %rax             # rax = i*m
    lea (%r14,%rax,8), %rsi     # rsi = A_row

    # Load ri = r[i] and broadcast for vector operations
    movsd (%r10,%rbx,8), %xmm6  # xmm6 = ri
    vbroadcastsd %xmm6, %ymm4    # ymm4 = {ri, ri, ri, ri}

    # Initialize dot-product accumulator (vector) and scalar qacc
    vxorpd %ymm0, %ymm0, %ymm0  # ymm0 = 0
    vxorpd %xmm5, %xmm5, %xmm5  # xmm5 = 0 (scalar for q[i])

    # j = 0
    xor %r11d, %r11d

    # If m < 4, skip vector loop
    cmp $4, %r12
    jl .Ltail_start

    # Vector loop condition: while j <= m-4, i.e., j < m-3
    lea -3(%r12), %rcx          # rcx = m-3

.Lvector_loop:
    cmp %rcx, %r11
    jge .Lvector_done

    # Load a, p, s for 4 consecutive columns
    vmovupd (%rsi,%r11,8), %ymm1    # a
    vmovupd (%r9,%r11,8), %ymm2     # p
    vmovupd (%r15,%r11,8), %ymm3    # s

    # acc += a * p
    vmulpd %ymm1, %ymm2, %ymm6
    vaddpd %ymm6, %ymm0, %ymm0

    # s = s + ri * a
    vmulpd %ymm4, %ymm1, %ymm6
    vaddpd %ymm6, %ymm3, %ymm3
    vmovupd %ymm3, (%r15,%r11,8)

    add $4, %r11
    jmp .Lvector_loop

.Lvector_done:
    # Reduce vector accumulator to scalar sum and add to qacc
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vaddsd %xmm0, %xmm5, %xmm5

.Ltail_start:
    # Tail loop for remaining columns (j < m)
    cmp %r12, %r11
    jge .Lrow_done

    # a = A_row[j]
    movsd (%rsi,%r11,8), %xmm1
    # p = p[j]
    movsd (%r9,%r11,8), %xmm2
    # qacc += a * p
    vmulsd %xmm1, %xmm2, %xmm2
    vaddsd %xmm2, %xmm5, %xmm5

    # s[j] += ri * a
    movsd (%r15,%r11,8), %xmm3
    vmulsd %xmm1, %xmm6, %xmm1   # ri * a
    vaddsd %xmm3, %xmm1, %xmm1
    vmovsd %xmm1, (%r15,%r11,8)

    inc %r11
    jmp .Ltail_start

.Lrow_done:
    # Store q[i]
    vmovsd %xmm5, (%r8,%rbx,8)  # q[i] = qacc
    inc %rbx
    jmp .Louter

.Lend:
    # Restore callee-saved registers and return
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
    .size bicg, .-bicg
