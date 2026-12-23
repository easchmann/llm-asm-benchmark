# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# Computes C = alpha * (A * B) + beta * C, where
#   A is ni x nk, B is nk x nj, C is ni x nj (row-major, doubles).
#
# Strategy: loop over rows i of A/C.  For each row, sweep the columns j in
# chunks of 8 (AVX, two ymm accumulators), then chunks of 4, then a scalar
# tail.  For a fixed column chunk the k-loop accumulates
#   acc = sum_k A[i][k] * B[k][j..j+w-1]
# using one broadcast of A[i][k] and w-wide FMA loads from B.  Finally
#   C[i][j..j+w-1] = alpha * acc + beta * C[i][j..j+w-1].
#
# Register use (callee-saved):
#   rbx = A + ni*nk*8      (end pointer for the i loop)
#   rbp = nj
#   r12 = nk
#   r13 = C base
#   r14 = A base
#   r15 = B base
#   ymm8/ymm9 = broadcast alpha / beta (persist for the whole call)
# Scratch inside loops: rax rcx rdx rsi rdi r8 r9 r10 r11.

    .text
    .p2align 4
    .globl gemm
    .type  gemm, @function
gemm:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq  $32, %rsp

    # Keep alpha/beta on the stack so we can broadcast them (memory-form
    # broadcasts only need the scalar 8 bytes, so alignment is irrelevant).
    vmovsd      %xmm0, (%rsp)
    vmovsd      %xmm1, 8(%rsp)
    vbroadcastsd (%rsp), %ymm8           # ymm8 = alpha in all lanes
    vbroadcastsd 8(%rsp), %ymm9          # ymm9 = beta in all lanes

    # Save arguments in persistent registers.
    movq        %rdx, %r12               # r12 = nk
    movq        %rsi, %rbp               # rbp = nj
    movq        %r9,  %r15               # r15 = B
    movq        %rcx, %r13               # r13 = C
    movq        %r8,  %r14               # r14 = A

    # rbx = A + ni*nk*8  (one-past-the-end pointer of A -> i loop bound)
    movq        %rdi, %rbx               # rbx = ni   (rdi still intact here)
    imulq       %r12, %rbx               # rbx = ni*nk
    leaq        (%r14,%rbx,8), %rbx      # rbx = A + ni*nk*8

    # Running row pointers.
    movq        %r14, %rdi               # rdi = current A row (starts at A)
    movq        %r13, %r11               # r11 = current C row (starts at C)

.Li_loop:
    xorl        %esi, %esi               # j = 0

    #---------------- 8-column vector chunks (two ymm accumulators) ------
.Lj8:
    movq        %rbp, %rax
    andq        $-8, %rax                # jend8 = nj & ~7
    leaq        8(%rsi), %rdx            # j + 8
    cmpq        %rax, %rdx
    ja          .Lj4                     # need j+8 <= nj & ~7

    vxorps      %ymm0, %ymm0, %ymm0      # acc0 (cols j..j+3)
    vxorps      %ymm1, %ymm1, %ymm1      # acc1 (cols j+4..j+7)
    leaq        (%r15,%rsi,8), %rcx      # rcx = &B[k][j]   (k starts at 0)
    leaq        32(%rcx), %r9            # r9  = &B[k][j+4]
    movq        %rdi, %r8                # r8  = &A[i][k]
    movq        %r12, %rdx               # rdx = k counter (nk)
.Lk8:
    vbroadcastsd (%r8), %ymm2            # A[i][k]
    vfmadd231pd (%rcx), %ymm2, %ymm0     # acc0 += A[i][k] * B[k][j..j+3]
    vfmadd231pd (%r9),  %ymm2, %ymm1     # acc1 += A[i][k] * B[k][j+4..j+7]
    addq        $8, %r8
    leaq        (%rcx,%rbp,8), %rcx      # next B row (stride nj)
    leaq        (%r9,%rbp,8), %r9
    subq        $1, %rdx
    jne         .Lk8

    # C[i][j..j+7] = alpha*acc + beta*C[i][j..j+7]
    leaq        (%r11,%rsi,8), %rcx      # &C[i][j]
    leaq        32(%rcx), %r9            # &C[i][j+4]
    vmulpd      %ymm8, %ymm0, %ymm0      # acc0 *= alpha
    vfmadd231pd (%rcx), %ymm9, %ymm0     # acc0 += beta * C
    vmulpd      %ymm8, %ymm1, %ymm1
    vfmadd231pd (%r9),  %ymm9, %ymm1
    vmovupd     %ymm0, (%rcx)
    vmovupd     %ymm1, (%r9)
    addq        $8, %rsi
    jmp         .Lj8

    #---------------- 4-column vector chunks -----------------------------
.Lj4:
    movq        %rbp, %rax
    andq        $-4, %rax                # jend4 = nj & ~3
    cmpq        %rax, %rsi
    jae         .Lj_scal

    vxorps      %ymm0, %ymm0, %ymm0      # acc (cols j..j+3)
    leaq        (%r15,%rsi,8), %rcx      # rcx = &B[k][j]
    movq        %rdi, %r9                # r9  = &A[i][k]
    movq        %r12, %rdx               # k = nk
.Lk4:
    vbroadcastsd (%r9), %ymm2
    vfmadd231pd (%rcx), %ymm2, %ymm0
    addq        $8, %r9
    leaq        (%rcx,%rbp,8), %rcx
    subq        $1, %rdx
    jne         .Lk4

    leaq        (%r11,%rsi,8), %rcx
    vmulpd      %ymm8, %ymm0, %ymm0
    vfmadd231pd (%rcx), %ymm9, %ymm0
    vmovupd     %ymm0, (%rcx)
    addq        $4, %rsi
    jmp         .Lj4

    #---------------- scalar tail columns -------------------------------
.Lj_scal:
    cmpq        %rbp, %rsi               # j < nj ?
    jae         .Lnext_i

    vxorps      %xmm2, %xmm2, %xmm2      # acc = 0
    leaq        (%r15,%rsi,8), %rcx      # rcx = &B[k][j]
    movq        %rdi, %r9                # r9  = &A[i][k]
    movq        %r12, %rdx               # k = nk
.LkS:
    vmovsd      (%r9), %xmm3             # A[i][k]
    vfmadd231sd (%rcx), %xmm3, %xmm2     # acc += A[i][k] * B[k][j]
    addq        $8, %r9
    leaq        (%rcx,%rbp,8), %rcx
    subq        $1, %rdx
    jne         .LkS

    leaq        (%r11,%rsi,8), %rcx
    vmulsd      %xmm8, %xmm2, %xmm2      # acc *= alpha
    vfmadd231sd (%rcx), %xmm9, %xmm2     # acc += beta * C[i][j]
    vmovsd      %xmm2, (%rcx)
    incq        %rsi
    jmp         .Lj_scal

    #---------------- advance to next row of A / C ----------------------
.Lnext_i:
    leaq        (%rdi,%r12,8), %rdi      # A row pointer += nk
    leaq        (%r11,%rbp,8), %r11      # C row pointer += nj
    cmpq        %rbx, %rdi
    jb          .Li_loop

.Ldone:
    vzeroupper
    addq        $32, %rsp
    popq        %r15
    popq        %r14
    popq        %r13
    popq        %r12
    popq        %rbp
    popq        %rbx
    ret

    .size gemm, .-gemm
