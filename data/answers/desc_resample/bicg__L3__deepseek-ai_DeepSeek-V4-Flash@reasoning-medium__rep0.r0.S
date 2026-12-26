.text
.globl bicg
.type bicg, @function
bicg:
    # Load r pointer (7th argument) from stack before modifying rsp
    mov 8(%rsp), %r10

    # Save callee-saved registers
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    # Move arguments to callee-saved / caller-saved registers
    mov %rdi, %r15      # m
    mov %rsi, %r14      # n
    mov %rdx, %r13      # A
    mov %rcx, %r12      # s
    mov %r8,  %r11      # q
    # %r9 = p, %r10 = r

    # Clear s vector to zero
    vxorpd %ymm0, %ymm0, %ymm0
    mov %r15, %rax      # m
    xor %rbx, %rbx      # j = 0

    cmp $4, %rax
    jb .Lclear_s_scalar
.Lclear_s_vec:
    vmovupd %ymm0, (%r12,%rbx,8)
    add $4, %rbx
    sub $4, %rax
    cmp $4, %rax
    jge .Lclear_s_vec
.Lclear_s_scalar:
    test %rax, %rax
    jz .Lclear_s_done
.Lclear_s_tail:
    movsd %xmm0, (%r12,%rbx,8)
    inc %rbx
    dec %rax
    jnz .Lclear_s_tail
.Lclear_s_done:

    # Main row loop: for i = 0 to n-1
    xor %rdi, %rdi      # i = 0
.Lrow_loop:
    cmp %r14, %rdi
    jge .Lrow_loop_end

    # Compute row pointer: rsi = A + i*m*8
    mov %rdi, %rax
    imul %r15, %rax
    lea (%r13,%rax,8), %rsi

    # Load r_i broadcast into ymm2
    vbroadcastsd (%r10,%rdi,8), %ymm2

    # Vector dot accumulator ymm1 = 0
    vxorpd %ymm1, %ymm1, %ymm1

    # Inner loop over j (columns)
    mov %r15, %rax      # m as remaining count
    xor %rbx, %rbx      # j = 0

    cmp $4, %rax
    jb .Linner_scalar

.Linner_vec:
    # Load row[j], p[j]
    vmovupd (%rsi,%rbx,8), %ymm3
    vmovupd (%r9,%rbx,8),  %ymm4

    # dot += row * p
    vmulpd %ymm3, %ymm4, %ymm5
    vaddpd %ymm1, %ymm5, %ymm1

    # s[j] += row * r_i
    vmulpd %ymm3, %ymm2, %ymm5
    vmovupd (%r12,%rbx,8), %ymm6
    vaddpd %ymm6, %ymm5, %ymm6
    vmovupd %ymm6, (%r12,%rbx,8)

    add $4, %rbx
    sub $4, %rax
    cmp $4, %rax
    jge .Linner_vec

.Linner_scalar:
    test %rax, %rax
    jz .Linner_done
    mov %rax, %rcx      # tail count

.Linner_scalar_loop:
    # dot += row[j] * p[j]
    movsd (%rsi,%rbx,8), %xmm3
    movsd (%r9,%rbx,8),  %xmm4
    mulsd %xmm3, %xmm4
    addsd %xmm4, %xmm1

    # s[j] += row[j] * r_i
    mulsd %xmm3, %xmm2
    movsd (%r12,%rbx,8), %xmm5
    addsd %xmm5, %xmm2
    movsd %xmm2, (%r12,%rbx,8)

    inc %rbx
    dec %rcx
    jnz .Linner_scalar_loop

.Linner_done:
    # Reduce ymm1 horizontally to a single double
    vextractf128 $1, %ymm1, %xmm3
    vaddpd %xmm1, %xmm3, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vmovsd %xmm1, (%r11,%rdi,8)   # q[i] = result

    inc %rdi
    jmp .Lrow_loop

.Lrow_loop_end:
    vzeroupper
    # Restore callee-saved registers
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
.size bicg, .-bicg
