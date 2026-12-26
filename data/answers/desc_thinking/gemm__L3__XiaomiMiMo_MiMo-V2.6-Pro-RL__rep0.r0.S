        .text
        .p2align 4
        .globl  gemm
        .type   gemm, @function
# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# System V AMD64 ABI:
#   rdi = ni, rsi = nj, rdx = nk
#   xmm0 = alpha, xmm1 = beta
#   rcx = C, r8 = A, r9 = B
#
# Row major layout:
#   A(i,k) = A[i*nk + k]
#   B(k,j) = B[k*nj + j]
#   C(i,j) = C[i*nj + j]
#
# Computes  C := alpha * (A*B) + beta * C
#
# Strategy:
#   Rows of C are handled two at a time.  For a fixed pair of rows and a
#   fixed 8 element wide column block the two rows are accumulated in
#   ymm registers while streaming down the B matrix, so C is read and
#   written exactly once per row pair.  Column leftovers are handled with
#   a 4 wide block and up to 3 scalar elements.  A trailing single row is
#   handled by a one row version of the same code.
#
gemm:
        pushq   %rbx
        pushq   %rbp
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r15              # r15 = rows left = ni
        movq    %rdx, %r14
        shlq    $3, %r14                # r14 = nk*8 = A row stride (bytes)
        movq    %rsi, %rbp
        shlq    $3, %rbp                # rbp = nj*8 = B and C row stride

        vbroadcastsd %xmm0, %ymm15      # ymm15 = alpha (all lanes)
        vbroadcastsd %xmm1, %ymm14      # ymm14 = beta  (all lanes)

# ---------------------------------------------------------------------------
# row loop: two rows at a time
# ---------------------------------------------------------------------------
.Lrows:
        cmpq    $2, %r15
        jl      .Lrow_tail

        movq    %rcx, %rdi              # rdi = C row 0 base
        leaq    (%rcx,%rbp,1), %rbx     # rbx = C row 1 base
        movq    %rbp, %r13
        shrq    $6, %r13                # r13 = floor(nj/8)  (8-double blocks)
        xorq    %rax, %rax              # rax = byte offset of column block

        # ---- column blocks of 8 doubles (2 rows) ------------------------
.Lpair_b8:
        testq   %r13, %r13
        jz      .Lpair_b4

        vpxor   %ymm0, %ymm0, %ymm0     # acc row0, cols j..j+3
        vpxor   %ymm1, %ymm1, %ymm1     # acc row0, cols j+4..j+7
        vpxor   %ymm2, %ymm2, %ymm2     # acc row1, cols j..j+3
        vpxor   %ymm3, %ymm3, %ymm3     # acc row1, cols j+4..j+7

        movq    %r8, %rsi               # rsi = A row 0 pointer
        leaq    (%r8,%r14,1), %rdx      # rdx = A row 1 pointer
        movq    %r9, %r11               # r11 = B row pointer
        movq    %r14, %r10
        shrq    $3, %r10                # r10 = nk (k counter)

.Lpair_b8_k:
        vbroadcastsd (%rsi), %ymm6      # a0 = A[i0][k]
        vbroadcastsd (%rdx), %ymm7      # a1 = A[i1][k]
        addq    $8, %rsi
        addq    $8, %rdx
        vmovupd (%r11,%rax,1), %ymm8    # b0 = B[k][j .. j+3]
        vmovupd 32(%r11,%rax,1), %ymm9  # b1 = B[k][j+4 .. j+7]
        addq    %rbp, %r11              # next row of B
        vfmadd231pd %ymm8, %ymm6, %ymm0
        vfmadd231pd %ymm9, %ymm6, %ymm1
        vfmadd231pd %ymm8, %ymm7, %ymm2
        vfmadd231pd %ymm9, %ymm7, %ymm3
        decq    %r10
        jnz     .Lpair_b8_k

        # C := beta*C + alpha*acc
        vmovupd (%rdi,%rax,1), %ymm10
        vmovupd 32(%rdi,%rax,1), %ymm11
        vmovupd (%rbx,%rax,1), %ymm4
        vmovupd 32(%rbx,%rax,1), %ymm5
        vmulpd  %ymm14, %ymm10, %ymm10
        vmulpd  %ymm14, %ymm11, %ymm11
        vmulpd  %ymm14, %ymm4, %ymm4
        vmulpd  %ymm14, %ymm5, %ymm5
        vfmadd231pd %ymm0, %ymm15, %ymm10
        vfmadd231pd %ymm1, %ymm15, %ymm11
        vfmadd231pd %ymm2, %ymm15, %ymm4
        vfmadd231pd %ymm3, %ymm15, %ymm5
        vmovupd %ymm10, (%rdi,%rax,1)
        vmovupd %ymm11, 32(%rdi,%rax,1)
        vmovupd %ymm4, (%rbx,%rax,1)
        vmovupd %ymm5, 32(%rbx,%rax,1)

        addq    $64, %rax
        decq    %r13
        jmp     .Lpair_b8

        # ---- one block of 4 doubles (2 rows), if present ----------------
.Lpair_b4:
        movq    %rbp, %r10
        subq    %rax, %r10
        cmpq    $32, %r10
        jb      .Lpair_sca

        vpxor   %ymm0, %ymm0, %ymm0     # acc row0
        vpxor   %ymm2, %ymm2, %ymm2     # acc row1
        movq    %r8, %rsi
        leaq    (%r8,%r14,1), %rdx
        movq    %r9, %r11
        movq    %r14, %r10
        shrq    $3, %r10

.Lpair_b4_k:
        vbroadcastsd (%rsi), %ymm6
        vbroadcastsd (%rdx), %ymm7
        addq    $8, %rsi
        addq    $8, %rdx
        vmovupd (%r11,%rax,1), %ymm8
        addq    %rbp, %r11
        vfmadd231pd %ymm8, %ymm6, %ymm0
        vfmadd231pd %ymm8, %ymm7, %ymm2
        decq    %r10
        jnz     .Lpair_b4_k

        vmovupd (%rdi,%rax,1), %ymm10
        vmovupd (%rbx,%rax,1), %ymm4
        vmulpd  %ymm14, %ymm10, %ymm10
        vmulpd  %ymm14, %ymm4, %ymm4
        vfmadd231pd %ymm0, %ymm15, %ymm10
        vfmadd231pd %ymm2, %ymm15, %ymm4
        vmovupd %ymm10, (%rdi,%rax,1)
        vmovupd %ymm4, (%rbx,%rax,1)

        addq    $32, %rax

        # ---- remaining 1..3 columns (2 rows) ---------------------------
.Lpair_sca:
        cmpq    %rbp, %rax
        jge     .Lpair_done

.Lpair_sca_loop:
        vpxor   %xmm0, %xmm0, %xmm0     # acc row0 (one element)
        vpxor   %xmm2, %xmm2, %xmm2     # acc row1 (one element)
        movq    %r8, %rsi
        leaq    (%r8,%r14,1), %rdx
        movq    %r9, %r11
        movq    %r14, %r10
        shrq    $3, %r10

.Lpair_sca_k:
        vmovsd  (%rsi), %xmm6
        vmovsd  (%rdx), %xmm7
        addq    $8, %rsi
        addq    $8, %rdx
        vmovsd  (%r11,%rax,1), %xmm8
        addq    %rbp, %r11
        vfmadd231sd %xmm8, %xmm6, %xmm0
        vfmadd231sd %xmm8, %xmm7, %xmm2
        decq    %r10
        jnz     .Lpair_sca_k

        vmovsd  (%rdi,%rax,1), %xmm10
        vmovsd  (%rbx,%rax,1), %xmm4
        vmulsd  %xmm14, %xmm10, %xmm10
        vmulsd  %xmm14, %xmm4, %xmm4
        vfmadd231sd %xmm0, %xmm15, %xmm10
        vfmadd231sd %xmm2, %xmm15, %xmm4
        vmovsd  %xmm10, (%rdi,%rax,1)
        vmovsd  %xmm4, (%rbx,%rax,1)

        addq    $8, %rax
        cmpq    %rbp, %rax
        jl      .Lpair_sca_loop

.Lpair_done:
        addq    %rbp, %rcx              # C advances by 2 rows
        addq    %rbp, %rcx
        addq    %r14, %r8               # A advances by 2 rows
        addq    %r14, %r8
        subq    $2, %r15
        jmp     .Lrows

# ---------------------------------------------------------------------------
# odd trailing row
# ---------------------------------------------------------------------------
.Lrow_tail:
        testq   %r15, %r15
        jz      .Ldone

        movq    %rcx, %rdi
        movq    %rbp, %r13
        shrq    $6, %r13
        xorq    %rax, %rax

        # ---- column blocks of 8 doubles (1 row) ------------------------
.Lone_b8:
        testq   %r13, %r13
        jz      .Lone_b4

        vpxor   %ymm0, %ymm0, %ymm0
        vpxor   %ymm1, %ymm1, %ymm1
        movq    %r8, %rsi
        movq    %r9, %r11
        movq    %r14, %r10
        shrq    $3, %r10

.Lone_b8_k:
        vbroadcastsd (%rsi), %ymm6
        addq    $8, %rsi
        vmovupd (%r11,%rax,1), %ymm8
        vmovupd 32(%r11,%rax,1), %ymm9
        addq    %rbp, %r11
        vfmadd231pd %ymm8, %ymm6, %ymm0
        vfmadd231pd %ymm9, %ymm6, %ymm1
        decq    %r10
        jnz     .Lone_b8_k

        vmovupd (%rdi,%rax,1), %ymm10
        vmovupd 32(%rdi,%rax,1), %ymm11
        vmulpd  %ymm14, %ymm10, %ymm10
        vmulpd  %ymm14, %ymm11, %ymm11
        vfmadd231pd %ymm0, %ymm15, %ymm10
        vfmadd231pd %ymm1, %ymm15, %ymm11
        vmovupd %ymm10, (%rdi,%rax,1)
        vmovupd %ymm11, 32(%rdi,%rax,1)

        addq    $64, %rax
        decq    %r13
        jmp     .Lone_b8

        # ---- one block of 4 doubles (1 row) ---------------------------
.Lone_b4:
        movq    %rbp, %r10
        subq    %rax, %r10
        cmpq    $32, %r10
        jb      .Lone_sca

        vpxor   %ymm0, %ymm0, %ymm0
        movq    %r8, %rsi
        movq    %r9, %r11
        movq    %r14, %r10
        shrq    $3, %r10

.Lone_b4_k:
        vbroadcastsd (%rsi), %ymm6
        addq    $8, %rsi
        vmovupd (%r11,%rax,1), %ymm8
        addq    %rbp, %r11
        vfmadd231pd %ymm8, %ymm6, %ymm0
        decq    %r10
        jnz     .Lone_b4_k

        vmovupd (%rdi,%rax,1), %ymm10
        vmulpd  %ymm14, %ymm10, %ymm10
        vfmadd231pd %ymm0, %ymm15, %ymm10
        vmovupd %ymm10, (%rdi,%rax,1)

        addq    $32, %rax

        # ---- remaining 1..3 columns (1 row) ---------------------------
.Lone_sca:
        cmpq    %rbp, %rax
        jge     .Ldone

.Lone_sca_loop:
        vpxor   %xmm0, %xmm0, %xmm0
        movq    %r8, %rsi
        movq    %r9, %r11
        movq    %r14, %r10
        shrq    $3, %r10

.Lone_sca_k:
        vmovsd  (%rsi), %xmm6
        addq    $8, %rsi
        vmovsd  (%r11,%rax,1), %xmm8
        addq    %rbp, %r11
        vfmadd231sd %xmm8, %xmm6, %xmm0
        decq    %r10
        jnz     .Lone_sca_k

        vmovsd  (%rdi,%rax,1), %xmm10
        vmulsd  %xmm14, %xmm10, %xmm10
        vfmadd231sd %xmm0, %xmm15, %xmm10
        vmovsd  %xmm10, (%rdi,%rax,1)

        addq    $8, %rax
        cmpq    %rbp, %rax
        jl      .Lone_sca_loop

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %rbp
        popq    %rbx
        ret

        .size   gemm, .-gemm
