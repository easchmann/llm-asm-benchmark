    .text
    .globl bicg
    .type bicg, @function
bicg:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # Arguments:
    #   m = rdi, n = rsi, A = rdx, s = rcx,
    #   q = r8, p = r9, r = 7th arg on stack
    mov %rdi, %r12              # m
    mov %rsi, %r13              # n
    mov %rdx, %r14              # A
    mov %rcx, %r15              # s
    mov 48(%rsp), %r10          # r

    # Zero all elements of s
    cld
    xor %eax, %eax
    mov %r12, %rcx
    mov %r15, %rdi
    rep stosq

    xor %ebx, %ebx              # i = 0

.Louter:
    cmp %r13, %rbx
    jge .Lend

    # A_row = A + i * m
    mov %rbx, %rax
    imul %r12, %rax
    lea (%r14,%rax,8), %rsi

    # ri = r[i], broadcast for vector loop
    movsd (%r10,%rbx,8), %xmm6
    vbroadcastsd %xmm6, %ymm4

    # q accumulator
    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %xmm5, %xmm5, %xmm5

    xor %r11d, %r11d            # j = 0

    # If m < 4, no vector part
    cmp $4, %r12
    jl .Ltail_start

    # Vector loop for blocks of 4 columns
    lea -3(%r12), %rcx          # rcx = m - 3
.Lvector_loop:
    cmp %rcx, %r11
    jge .Lvector_done

    vmovupd (%rsi,%r11,8), %ymm1   # a
    vmovupd (%r9,%r11,8), %ymm2    # p
    vmovupd (%r15,%r11,8), %ymm3   # s

    # qvec += a * p
    vmulpd %ymm2, %ymm1, %ymm7
    vaddpd %ymm7, %ymm0, %ymm0

    # s = s + ri * a
    vmulpd %ymm4, %ymm1, %ymm7
    vaddpd %ymm7, %ymm3, %ymm3
    vmovupd %ymm3, (%r15,%r11,8)

    add $4, %r11
    jmp .Lvector_loop

.Lvector_done:
    # Reduce 4-lane qvec to scalar
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vaddsd %xmm0, %xmm5, %xmm5

.Ltail_start:
    cmp %r12, %r11
    jge .Lrow_done

    # scalar tail
    movsd (%rsi,%r11,8), %xmm1   # a
    movsd (%r9,%r11,8), %xmm2    # p
    vmulsd %xmm1, %xmm2, %xmm2
    vaddsd %xmm2, %xmm5, %xmm5   # qacc += a*p

    movsd (%r15,%r11,8), %xmm3   # old s[j]
    vmulsd %xmm1, %xmm6, %xmm1   # ri * a
    vaddsd %xmm3, %xmm1, %xmm1
    vmovsd %xmm1, (%r15,%r11,8)  # s[j] += ri * a

    inc %r11
    jmp .Ltail_start

.Lrow_done:
    vmovsd %xmm5, (%r8,%rbx,8)   # q[i] = qacc
    inc %rbx
    jmp .Louter

.Lend:
    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
    .size bicg, .-bicg
