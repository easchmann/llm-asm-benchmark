.globl bicg
.text
bicg:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $16, %rsp

    # Move arguments to callee-saved or local storage
    movq %rdi, %rbx               # m
    movq %rsi, %r12               # n
    movq %rdx, %r13               # A
    movq %rcx, %r14               # s
    movq %r8, %r15                # q
    movq %r9, -64(%rbp)           # p
    movq 16(%rbp), %rax
    movq %rax, -56(%rbp)          # r

    movq %r13, %rcx               # row_ptr = A
    movq %r15, %r8                # q_ptr = q
    xorl %r10d, %r10d             # j = 0

.Lrow_loop:
    cmpq %r12, %r10
    jge .Lexit

    # Load rj = r[j]
    movq -56(%rbp), %r11
    vmovsd (%r11,%r10,8), %xmm7

    # i = 0
    xorl %edx, %edx

    # Vector accumulator for q
    vxorpd %ymm0, %ymm0, %ymm0

    # If m < 4, skip vector loop
    cmpq $4, %rbx
    jl .Lno_vector

.Lvector_loop:
    leaq 3(%rdx), %r11
    cmpq %rbx, %r11
    jge .Lno_vector

    # Load A[i..i+3]
    vmovupd (%rcx,%rdx,8), %ymm1

    # Load p[i..i+3]
    movq -64(%rbp), %r11
    vmovupd (%r11,%rdx,8), %ymm2

    # q partial sum
    vmulpd %ymm2, %ymm1, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0

    # s update: s[i] += A[i]*rj
    vmovupd (%r14,%rdx,8), %ymm4
    vbroadcastsd %xmm7, %ymm5
    vmulpd %ymm5, %ymm1, %ymm6
    vaddpd %ymm6, %ymm4, %ymm4
    vmovupd %ymm4, (%r14,%rdx,8)

    addq $4, %rdx
    jmp .Lvector_loop

.Lno_vector:
    # Horizontal sum of ymm0 -> xmm6
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm0, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vmovsd %xmm1, %xmm6

.Lscalar_loop:
    cmpq %rbx, %rdx
    jge .Lscalar_done

    # aij = A[row_ptr + i]
    movsd (%rcx,%rdx,8), %xmm1

    # p[i]
    movq -64(%rbp), %r11
    movsd (%r11,%rdx,8), %xmm2

    # q += aij * p[i]
    vmulsd %xmm2, %xmm1, %xmm3
    vaddsd %xmm3, %xmm6, %xmm6

    # s[i] += aij * rj
    movsd (%r14,%rdx,8), %xmm4
    vmulsd %xmm7, %xmm1, %xmm5
    vaddsd %xmm5, %xmm4, %xmm4
    movsd %xmm4, (%r14,%rdx,8)

    incq %rdx
    jmp .Lscalar_loop

.Lscalar_done:
    # Store q[j]
    movsd %xmm6, (%r8)

    # Update row_ptr += m*8
    movq %rbx, %rax
    shlq $3, %rax
    addq %rax, %rcx

    # q_ptr += 8
    addq $8, %r8

    incq %r10
    jmp .Lrow_loop

.Lexit:
    addq $16, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
