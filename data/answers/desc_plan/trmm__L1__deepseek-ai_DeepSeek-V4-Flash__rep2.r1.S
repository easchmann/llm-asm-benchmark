.globl trmm
.text

# void trmm(long m, long n, double alpha, const double *A, double *B)
# System V: rdi=m, rsi=n, xmm0=alpha, rdx=A, rcx=B

trmm:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Preserve alpha in xmm15 (scalar)
    movsd %xmm0, %xmm15
    # Broadcast alpha to ymm14
    vbroadcastsd %xmm0, %ymm14

    # Precompute strides
    movq %rdi, %r11          # m
    shlq $3, %r11            # m*8 = stride_A
    movq %r11, %r13
    movq %rsi, %r12          # n
    shlq $3, %r12            # n*8 = stride_B

    # If n < 4, go all-scalar
    cmpq $4, %rsi
    jl  .Lscalar_all

    # ========== Vector path (n >= 4) ==========
    xorq %r8, %r8            # i = 0
.Li_loop_vec:
    cmpq %rdi, %r8
    jge .Ldone

    # j loop chunks of 4
    xorq %r9, %r9            # j_chunk = 0
.Lj_loop_vec:
    leaq -4(%rsi), %rax
    cmpq %rax, %r9
    jg  .Ltail_vec_start

    # acc = 0
    vxorpd %ymm1, %ymm1, %ymm1

    # k = i+1
    leaq 1(%r8), %r10
    cmpq %rdi, %r10
    jge .Lno_k_vec          # no inner k

    # A_ptr = A + ((i+1)*m + i)*8
    movq %r10, %r11
    imulq %rdi, %r11
    addq %r8, %r11
    shlq $3, %r11
    addq %rdx, %r11

    # B_ptr = B + ((i+1)*n + j)*8
    movq %r10, %r15
    imulq %rsi, %r15
    addq %r9, %r15
    shlq $3, %r15
    addq %rcx, %r15

.Lk_loop_vec:
    movsd (%r11), %xmm2
    vbroadcastsd %xmm2, %ymm2
    vmovupd (%r15), %ymm3
    vfmadd231pd %ymm2, %ymm3, %ymm1

    addq %r13, %r11          # A_ptr += stride_A
    addq %r12, %r15          # B_ptr += stride_B

    # stop when k == m  (check if A_ptr reached A + m*m*8)
    movq %r11, %r14
    subq %rdx, %r14
    shrq $3, %r14            # (A_ptr - A)/8 = k*m + i
    movq %r14, %rax          # k*m + i
    subq %r8, %rax           # k*m
    cqto
    idivq %rdi               # k
    cmpq %rdi, %rax
    jl  .Lk_loop_vec

.Lno_k_vec:
    # B_ptr = B + (i*n + j)*8
    movq %r8, %r10
    imulq %rsi, %r10
    addq %r9, %r10
    shlq $3, %r10
    addq %rcx, %r10

    vmovupd (%r10), %ymm4
    vaddpd %ymm1, %ymm4, %ymm4
    vmulpd %ymm14, %ymm4, %ymm4
    vmovupd %ymm4, (%r10)

    # next j chunk
    addq $4, %r9
    jmp .Lj_loop_vec

.Ltail_vec_start:
    jmp .Lscalar_tail_entry

# ========== Scalar all (n < 4) ==========
.Lscalar_all:
    xorq %r8, %r8
.Li_loop_scalar:
    cmpq %rdi, %r8
    jge .Ldone

    xorq %r9, %r9
.Lj_loop_scalar:
    cmpq %rsi, %r9
    jge .Lnext_i_scalar

    vxorpd %xmm1, %xmm1, %xmm1
    leaq 1(%r8), %r10        # k = i+1
    cmpq %rdi, %r10
    jge .Lno_k_scalar

    # A_ptr = A + ((i+1)*m + i)*8
    movq %r10, %r11
    imulq %rdi, %r11
    addq %r8, %r11
    shlq $3, %r11
    addq %rdx, %r11

    # B_ptr = B + ((i+1)*n + j)*8
    movq %r10, %r15
    imulq %rsi, %r15
    addq %r9, %r15
    shlq $3, %r15
    addq %rcx, %r15

.Lk_loop_scalar:
    movsd (%r11), %xmm2
    movsd (%r15), %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1

    addq %r13, %r11
    addq %r12, %r15

    # check k < m
    movq %r11, %r14
    subq %rdx, %r14
    shrq $3, %r14
    movq %r14, %rax
    subq %r8, %rax           # k*m
    cqto
    idivq %rdi
    cmpq %rdi, %rax
    jl  .Lk_loop_scalar

.Lno_k_scalar:
    # B[i][j]
    movq %r8, %r10
    imulq %rsi, %r10
    addq %r9, %r10
    shlq $3, %r10
    addq %rcx, %r10

    movsd (%r10), %xmm4
    addsd %xmm1, %xmm4
    mulsd %xmm15, %xmm4
    movsd %xmm4, (%r10)

    incq %r9
    jmp .Lj_loop_scalar

.Lnext_i_scalar:
    incq %r8
    jmp .Li_loop_scalar

# ========== Scalar tail handler for vector path ==========
.Lscalar_tail_entry:
    # r9 holds current j
    cmpq %rsi, %r9
    jge .Lnext_i_after_tail

.Ltail_column:
    vxorpd %xmm1, %xmm1, %xmm1
    leaq 1(%r8), %r10
    cmpq %rdi, %r10
    jge .Lno_k_tail

    # A_ptr = A + ((i+1)*m + i)*8
    movq %r10, %r11
    imulq %rdi, %r11
    addq %r8, %r11
    shlq $3, %r11
    addq %rdx, %r11

    # B_ptr = B + ((i+1)*n + j)*8
    movq %r10, %r15
    imulq %rsi, %r15
    addq %r9, %r15
    shlq $3, %r15
    addq %rcx, %r15

.Lk_loop_tail:
    movsd (%r11), %xmm2
    movsd (%r15), %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1

    addq %r13, %r11
    addq %r12, %r15

    movq %r11, %r14
    subq %rdx, %r14
    shrq $3, %r14
    movq %r14, %rax
    subq %r8, %rax
    cqto
    idivq %rdi
    cmpq %rdi, %rax
    jl  .Lk_loop_tail

.Lno_k_tail:
    # B[i][j]
    movq %r8, %r10
    imulq %rsi, %r10
    addq %r9, %r10
    shlq $3, %r10
    addq %rcx, %r10

    movsd (%r10), %xmm4
    addsd %xmm1, %xmm4
    mulsd %xmm15, %xmm4
    movsd %xmm4, (%r10)

    incq %r9
    cmpq %rsi, %r9
    jl  .Ltail_column

.Lnext_i_after_tail:
    incq %r8
    cmpq %rdi, %r8
    jge .Ldone
    xorq %r9, %r9
    jmp .Lj_loop_vec

# ========== Done ==========
.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.section .note.GNU-stack,"",@progbits
