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

    # Preserve alpha (scalar) in xmm15 for scalar tail.
    movsd %xmm0, %xmm15

    # Broadcast alpha into ymm14 (for vector path).
    vbroadcastsd %xmm0, %ymm14

    # Precompute strides.
    movq %rdi, %r11          # m
    shlq $3, %r11            # m*8 = stride_A
    movq %r11, %r13
    movq %rsi, %r12          # n
    shlq $3, %r12            # n*8 = stride_B

    # If n < 4, go to scalar all columns.
    cmpq $4, %rsi
    jl  .Lscalar_all

    # ========== Vector path (n >= 4) ==========
    xorq %r8, %r8            # i = 0
.Li_loop_vec:
    cmpq %rdi, %r8
    jge .Ldone

    # j loop in chunks of 4.
    xorq %r9, %r9            # j_chunk = 0
.Lj_loop_vec:
    leaq -4(%rsi), %rax
    cmpq %rax, %r9
    jg  .Ltail_vec_start

    # Initialize acc = 0 (ymm1).
    vxorpd %ymm1, %ymm1, %ymm1

    # Build initial A_ptr and B_ptr for k = i+1.
    leaq 1(%r8), %r10        # k = i+1
    cmpq %rdi, %r10
    jge .Lno_k_vec          # if no k, skip inner loop

    # address of A[k][i] = A + ((k*m) + i)*8
    imulq %rdi, %r10         # k*m
    addq %r8, %r10           # + i
    shlq $3, %r10
    addq %rdx, %r10          # A_ptr

    # address of B[k][j] = B + ((k*n) + j)*8
    movq 1(%r8), %r11        # k = i+1 (spill from above)
    imulq %rsi, %r11         # k*n
    addq %r9, %r11           # + j
    shlq $3, %r11
    addq %rcx, %r11          # B_ptr

    # Inner k loop using pointers.
.Lk_loop_vec:
    # load a = A[k][i]
    movsd (%r10), %xmm2
    vbroadcastsd %xmm2, %ymm2

    # load B[k][j..j+3]
    vmovupd (%r11), %ymm3

    # acc += a * b
    vfmadd231pd %ymm2, %ymm3, %ymm1

    # advance to next k
    addq %r13, %r10          # A_ptr += stride_A
    addq %r12, %r11          # B_ptr += stride_B

    # Check if we have more k (k < m)
    movq %r10, %r14
    subq %rdx, %r14
    shrq $3, %r14            # (A_ptr - A) / 8 = k*m + i
    movq %r14, %r15
    subq %r8, %r15           # k*m
    movq %r15, %rax
    xorq %rdx, %rdx
    divq %rdi                # k = (k*m) / m (rest in rdx is 0 if correct)
    cmpq %rdi, %rax
    jl  .Lk_loop_vec

.Lno_k_vec:
    # B[i][j..j+3] update
    # address of B[i][j] = B + (i*n + j)*8
    movq %r8, %r10
    imulq %rsi, %r10
    addq %r9, %r10
    shlq $3, %r10
    addq %rcx, %r10          # currentB

    vmovupd (%r10), %ymm4
    vaddpd %ymm1, %ymm4, %ymm4
    vmulpd %ymm14, %ymm4, %ymm4
    vmovupd %ymm4, (%r10)

    # next j chunk
    addq $4, %r9
    jmp .Lj_loop_vec

.Ltail_vec_start:
    # handle tail (n % 4) with scalar loop
    # j from current r9 to n-1
    jmp .Lscalar_tail_entry

    # After vector loop for this i, increment i
    addq $1, %r8
    jmp .Li_loop_vec

# ========== Scalar all (n < 4) ==========
.Lscalar_all:
    xorq %r8, %r8            # i = 0
.Li_loop_scalar:
    cmpq %rdi, %r8
    jge .Ldone

    xorq %r9, %r9            # j = 0
.Lj_loop_scalar:
    cmpq %rsi, %r9
    jge .Lnext_i_scalar

    # compute sum = sum_{k=i+1}^{m-1} A[k][i]*B[k][j]
    vxorpd %xmm1, %xmm1, %xmm1
    leaq 1(%r8), %r10        # k = i+1
    cmpq %rdi, %r10
    jge .Lno_k_scalar

    # address of A[k][i] = A + ((k*m)+i)*8
    movq %r10, %r11
    imulq %rdi, %r11         # k*m
    addq %r8, %r11           # + i
    shlq $3, %r11
    addq %rdx, %r11          # A_ptr

    # address of B[k][j] = B + ((k*n)+j)*8
    movq %r10, %r12_tmp
    imulq %rsi, %r12_tmp     # k*n
    addq %r9, %r12_tmp
    shlq $3, %r12_tmp
    addq %rcx, %r12_tmp      # B_ptr

.Lk_loop_scalar:
    movsd (%r11), %xmm2      # a
    movsd (%r12_tmp), %xmm3  # b
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1

    addq %r13, %r11
    addq %r12, %r12_tmp
    # check k < m
    movq %r11, %r14
    subq %rdx, %r14
    shrq $3, %r14            # (A_ptr -A)/8 = k*m+i
    movq %r14, %r15
    subq %r8, %r15           # k*m
    movq %r15, %rax
    xorq %rdx, %rdx
    divq %rdi                # k
    cmpq %rdi, %rax
    jl  .Lk_loop_scalar

.Lno_k_scalar:
    # B[i][j] update
    movq %r8, %r10
    imulq %rsi, %r10
    addq %r9, %r10
    shlq $3, %r10
    addq %rcx, %r10          # currentB

    movsd (%r10), %xmm4
    addsd %xmm1, %xmm4
    mulsd %xmm15, %xmm4      # alpha
    movsd %xmm4, (%r10)

    incq %r9
    jmp .Lj_loop_scalar

.Lnext_i_scalar:
    incq %r8
    jmp .Li_loop_scalar

# ========== Scalar tail handler (for vector path) ==========
.Lscalar_tail_entry:
    # current i is in r8, current j in r9
    cmpq %rsi, %r9
    jge .Lnext_i_after_tail

.Ltail_column:
    vxorpd %xmm1, %xmm1, %xmm1
    leaq 1(%r8), %r10        # k = i+1
    cmpq %rdi, %r10
    jge .Lno_k_tail

    # A_ptr = A + ((k*m)+i)*8
    movq %r10, %r11
    imulq %rdi, %r11
    addq %r8, %r11
    shlq $3, %r11
    addq %rdx, %r11

    # B_ptr = B + ((k*n)+j)*8
    movq %r10, %r12_tmp2
    imulq %rsi, %r12_tmp2
    addq %r9, %r12_tmp2
    shlq $3, %r12_tmp2
    addq %rcx, %r12_tmp2

.Lk_loop_tail:
    movsd (%r11), %xmm2
    movsd (%r12_tmp2), %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1

    addq %r13, %r11
    addq %r12, %r12_tmp2
    # check k < m
    movq %r11, %r14
    subq %rdx, %r14
    shrq $3, %r14
    movq %r14, %r15
    subq %r8, %r15
    movq %r15, %rax
    xorq %rdx, %rdx
    divq %rdi
    cmpq %rdi, %rax
    jl  .Lk_loop_tail

.Lno_k_tail:
    # update B[i][j]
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
    # restart vector loop for next i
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

# Define a temporary label for the second calculation in scalar all
.section .note.GNU-stack,"",@progbits
