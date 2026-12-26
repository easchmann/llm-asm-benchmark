/* x86-64 Linux, System V
 * void heat3d(long tsteps, long n, double *A, double *B)
 */

.text
.globl heat3d
.type heat3d, @function
.p2align 4

heat3d:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r14      # tsteps
    movq %rsi, %r13      # n
    movq %rdx, %r12      # A
    movq %rcx, %r15      # B

    # Precompute strides
    movq %r13, %rax
    imulq $8, %rax       # stride_j = n*8
    movq %r13, %rbx
    imulq %rax, %rbx     # stride_i = n*n*8

    cmpq $0, %r14
    je .Ldone

.Ltstep_loop:
    movq %r12, %r9
    movq %r15, %r8
    call .Ldo_step

    movq %r15, %r9
    movq %r12, %r8
    call .Ldo_step

    decq %r14
    jne .Ltstep_loop

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.Ldo_step:
    # r9 = Src, r8 = Dst
    # r13 = n, rax = stride_j, rbx = stride_i
    
    movq $1, %rcx         # i = 1
.Li_loop:
    movq $1, %rdx         # j = 1
.Lj_loop:
    # Compute offset for S[i, j, 1]
    movq %rcx, %rsi
    imulq %r13, %rsi      # i*n
    addq %rdx, %rsi       # i*n + j
    imulq %r13, %rsi      # (i*n+j)*n
    addq $1, %rsi         # +1
    imulq $8, %rsi        # bytes

    leaq (%r9, %rsi), %r11  # r11 = Src_ptr
    leaq (%r8, %rsi), %r10  # r10 = Dst_ptr

    # len_k = n - 3
    movq %r13, %rax
    subq $3, %rax
    movq %rax, %r12
    shrq $2, %r12         # vec_count
    andq $3, %rax         # rem_count

    testq %r12, %r12
    jle .Lk_scalar

.Lk_vec:
    vmovupd (%r11), %ymm0

    leaq (%r11, %rbx), %r13
    vmovupd (%r13), %ymm1

    leaq -%rbx(%r11), %r13
    vmovupd (%r13), %ymm2

    # Need stride_j. Recompute.
    movq %r13, %rax
    imulq $8, %rax

    leaq (%r11, %rax), %r13
    vmovupd (%r13), %ymm3

    leaq -%rax(%r11), %r13
    vmovupd (%r13), %ymm4

    leaq 8(%r11), %r13
    vmovupd (%r13), %ymm5

    leaq -8(%r11), %r13
    vmovupd (%r13), %ymm6

    vaddpd %ymm2, %ymm1
    vaddpd %ymm3, %ymm1
    vaddpd %ymm4, %ymm1
    vaddpd %ymm5, %ymm1
    vaddpd %ymm6, %ymm1

    vmulpd .LC1, %ymm0, %ymm0
    vsubpd %ymm0, %ymm1

    vmulpd .LC2, %ymm1, %ymm1

    vmovupd (%r11), %ymm0
    vaddpd %ymm0, %ymm1

    vmovupd %ymm1, (%r10)

    addq $32, %r11
    addq $32, %r10
    decq %r12
    jne .Lk_vec

.Lk_scalar:
    testq %rax, %rax
    jle .Lk_done

.Lk_scalar_loop:
    movsd (%r11), %xmm0
    leaq (%r11, %rbx), %r13
    movsd (%r13), %xmm1
    leaq -%rbx(%r11), %r13
    movsd (%r13), %xmm2

    movq %r13, %rax
    imulq $8, %rax

    leaq (%r11, %rax), %r13
    movsd (%r13), %xmm3
    leaq -%rax(%r11), %r13
    movsd (%r13), %xmm4
    leaq 8(%r11), %r13
    movsd (%r13), %xmm5
    leaq -8(%r11), %r13
    movsd (%r13), %xmm6

    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    addsd %xmm4, %xmm1
    addsd %xmm5, %xmm1
    addsd %xmm6, %xmm1

    mulsd .LC1, %xmm0
    subsd %xmm0, %xmm1

    mulsd .LC2, %xmm1

    movsd (%r11), %xmm0
    addsd %xmm0, %xmm1

    movsd %xmm1, (%r10)

    addq $8, %r11
    addq $8, %r10
    decq %rax
    jne .Lk_scalar_loop

.Lk_done:
    addq $1, %rdx
    leaq -1(%r13), %rax
    cmpq %rax, %rdx
    jl .Lj_loop

    addq $1, %rcx
    leaq -1(%r13), %rax
    cmpq %rax, %rcx
    jl .Li_loop

    ret

.LC1:
    .double 6.0
.LC2:
    .double 0.125
