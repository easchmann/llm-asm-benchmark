# =============================================================================
#  void gemm(long ni, long nj, long nk, double alpha, double beta,
#            double *C, const double *A, const double *B)
#
#  for i:   C[i][j] *= beta
#           C[i][j] += alpha * A[i][k] * B[k][j]   (k outer, j inner, row-major)
#
#  System V AMD64: ni=%rdi, nj=%rsi, nk=%rdx, alpha=%xmm0, beta=%xmm1,
#                  C=%rcx, A=%r8, B=%r9.  GNU assembler, AT&T syntax.
#
#  Plain AVX (256-bit), no FMA, so every array element sees exactly the
#  same sequence of rounded operations in the same order as the naive
#  scalar loop:
#        t1 = round(alpha * A[i][k])
#        t2 = round(t1 * B[k][j])
#        c  = round(c + t2)          (starting from round(beta * C[i][j]))
#  Only independent elements are computed together (SIMD lanes).
#
#  The per-k scalar "alpha * A[i][k]" is broadcast with vbroadcastsd,
#  which loads exactly 8 bytes.  (The 256-bit memory form of vmovddup
#  must NOT be used here: it loads 32 bytes and only duplicates pairs
#  of qwords, which corrupts lanes 1 and 3.)
#
#  Structure: for each C row, columns are processed in tiles of 16 doubles
#  (4 YMM).  A tile is scaled by beta once, lives in registers while the
#  whole k loop runs, and is stored back once, so B is streamed exactly
#  once per (row, column tile).  Ragged ends use 8-wide and 4-wide tiles,
#  finally a scalar loop for the 1..3 remaining doubles.
# =============================================================================
        .text
        .globl  gemm
        .type   gemm, @function
        .p2align 4
gemm:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14

        mov     %rsi, %rbx
        shl     $3, %rbx                # rbx = nj*8 : row stride (bytes) of B and C
        mov     %rdx, %rbp
        shl     $3, %rbp                # rbp = nk*8 : row stride (bytes) of A

        mov     %rcx, %r12              # r12 = current C row
        mov     %r8,  %r13              # r13 = current A row
        mov     %r9,  %r14              # r14 = B

        vmovddup %xmm0, %xmm4           # xmm4 = { alpha, alpha }
        vinsertf128 $1, %xmm4, %ymm4, %ymm4
                                        # ymm4 = alpha broadcast, xmm4 = alpha
        vmovddup %xmm1, %xmm5           # xmm5 = { beta, beta }
        vinsertf128 $1, %xmm5, %ymm5, %ymm5
                                        # ymm5 = beta broadcast, xmm5 = beta

        test    %rdi, %rdi              # guard (ni >= 1 per spec)
        jz      .Ldone

.Lrow:                                  # ---- one C row per iteration ----
        xor     %r11d, %r11d            # r11 = byte offset inside the row
        mov     %rbx, %rsi              # rsi = bytes of this row still to do
        .p2align 4
.Lchunk16:                              # ---- 16 doubles (4 x YMM) ----
        cmp     $128, %rsi
        jb      .Ltail8
        lea     (%r12,%r11), %rcx       # rcx = &C[i][j0]
        vmovupd (%rcx), %ymm0
        vmulpd  %ymm5, %ymm0, %ymm0     # acc0 = beta * C[i][j0+0..3]
        vmovupd 32(%rcx), %ymm1
        vmulpd  %ymm5, %ymm1, %ymm1
        vmovupd 64(%rcx), %ymm2
        vmulpd  %ymm5, %ymm2, %ymm2
        vmovupd 96(%rcx), %ymm3
        vmulpd  %ymm5, %ymm3, %ymm3
        xor     %eax, %eax              # rax = k*8 (byte offset into A row)
        lea     (%r14,%r11), %r10       # r10 = &B[0][j0]
        .p2align 4
.Lk16:
        vbroadcastsd (%r13,%rax), %ymm6 # all lanes = A[i][k]
        vmulpd  %ymm4, %ymm6, %ymm6     # ab = alpha * A[i][k]
        vmulpd  (%r10), %ymm6, %ymm7    # ab * B[k][j0..j0+3]
        vaddpd  %ymm7, %ymm0, %ymm0
        vmulpd  32(%r10), %ymm6, %ymm7
        vaddpd  %ymm7, %ymm1, %ymm1
        vmulpd  64(%r10), %ymm6, %ymm7
        vaddpd  %ymm7, %ymm2, %ymm2
        vmulpd  96(%r10), %ymm6, %ymm7
        vaddpd  %ymm7, %ymm3, %ymm3
        add     %rbx, %r10              # advance to next B row
        add     $8, %rax
        cmp     %rbp, %rax
        jb      .Lk16
        vmovupd %ymm0, (%rcx)
        vmovupd %ymm1, 32(%rcx)
        vmovupd %ymm2, 64(%rcx)
        vmovupd %ymm3, 96(%rcx)
        add     $128, %r11
        sub     $128, %rsi
        jmp     .Lchunk16

.Ltail8:                                # ---- 8 doubles (2 x YMM) ----
        cmp     $64, %rsi
        jb      .Ltail4
        lea     (%r12,%r11), %rcx
        vmovupd (%rcx), %ymm0
        vmulpd  %ymm5, %ymm0, %ymm0
        vmovupd 32(%rcx), %ymm1
        vmulpd  %ymm5, %ymm1, %ymm1
        xor     %eax, %eax
        lea     (%r14,%r11), %r10
        .p2align 4
.Lk8:
        vbroadcastsd (%r13,%rax), %ymm6
        vmulpd  %ymm4, %ymm6, %ymm6
        vmulpd  (%r10), %ymm6, %ymm7
        vaddpd  %ymm7, %ymm0, %ymm0
        vmulpd  32(%r10), %ymm6, %ymm7
        vaddpd  %ymm7, %ymm1, %ymm1
        add     %rbx, %r10
        add     $8, %rax
        cmp     %rbp, %rax
        jb      .Lk8
        vmovupd %ymm0, (%rcx)
        vmovupd %ymm1, 32(%rcx)
        add     $64, %r11
        sub     $64, %rsi
        jmp     .Ltail8

.Ltail4:                                # ---- 4 doubles (1 x YMM) ----
        cmp     $32, %rsi
        jb      .Ltailscalar
        lea     (%r12,%r11), %rcx
        vmovupd (%rcx), %ymm0
        vmulpd  %ymm5, %ymm0, %ymm0
        xor     %eax, %eax
        lea     (%r14,%r11), %r10
        .p2align 4
.Lk4:
        vbroadcastsd (%r13,%rax), %ymm6
        vmulpd  %ymm4, %ymm6, %ymm6
        vmulpd  (%r10), %ymm6, %ymm7
        vaddpd  %ymm7, %ymm0, %ymm0
        add     %rbx, %r10
        add     $8, %rax
        cmp     %rbp, %rax
        jb      .Lk4
        vmovupd %ymm0, (%rcx)
        add     $32, %r11
        sub     $32, %rsi
        jmp     .Ltail4

.Ltailscalar:                           # ---- remaining 1..3 doubles ----
        test    %rsi, %rsi
        jz      .Lrowdone
        lea     (%r12,%r11), %rdx       # rdx = &C[i][j]
        .p2align 4
.Lsj:
        vmovsd  (%rdx), %xmm7           # c = C[i][j]
        vmulsd  %xmm5, %xmm7, %xmm7     # c *= beta
        xor     %eax, %eax
        lea     (%r14,%r11), %r10       # r10 = &B[k][j]
        .p2align 4
.Lsk:
        vmovsd  (%r13,%rax), %xmm1      # A[i][k]
        vmulsd  %xmm4, %xmm1, %xmm1     # t = alpha * A[i][k]
        vmulsd  (%r10), %xmm1, %xmm1    # t *= B[k][j]
        vaddsd  %xmm1, %xmm7, %xmm7     # c += t
        add     %rbx, %r10
        add     $8, %rax
        cmp     %rbp, %rax
        jb      .Lsk
        vmovsd  %xmm7, (%rdx)
        add     $8, %rdx
        add     $8, %r11
        sub     $8, %rsi
        jnz     .Lsj

.Lrowdone:
        add     %rbx, %r12              # advance to next C row
        add     %rbp, %r13              # advance to next A row
        dec     %rdi
        jnz     .Lrow

.Ldone:
        vzeroupper
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret

        .size   gemm, .-gemm
        .section .note.GNU-stack,"",@progbits
