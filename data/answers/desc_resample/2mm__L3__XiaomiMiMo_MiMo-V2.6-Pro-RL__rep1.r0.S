# ---------------------------------------------------------------------------
#  void mm2(long ni, long nj, long nk, long nl,
#           double alpha, double beta,
#           double *tmp, const double *A, const double *B,
#           const double *C, double *D)
#
#   tmp = alpha * (A * B)          (ni x nj)
#   D   = beta  * D + tmp * C      (ni x nl)
#
#   All matrices are row major.  tmp is scratch space.
#
#   x86-64 System V, GNU as, AVX (SSE2/AVX/AVX2 only, no AVX-512),
#   no calls to other functions.
# ---------------------------------------------------------------------------

        .text
        .p2align 4

# =============================================================================
# gemm macro
#
#   Y[0:NR][0:NC]  =  betaY * Y  +  mult * ( X[0:NR][0:K] * Z[0:K][0:NC] )
#
#   X : NR x K   row major  (row stride = 8*K bytes)
#   Z : K  x NC  row major  (row stride = 8*NC bytes)
#   Y : NR x NC  row major  (row stride = 8*NC bytes)
#
# registers on entry:
#   r12 = NR,  r13 = NC,  r14 = K
#   r8  = X base, r9 = Z base, r15 = Y base
#   ymm11 = mult  (broadcast), ymm12 = betaY (broadcast)
#
# scratch stack slots (relative to %rsp):
#   0x58  X current row/block pointer
#   0x60  outer row index (tail columns pass)
#   0x70  byte limit of the 8 column wide windows  = 8*(NC & ~7)
#   0x78  rows covered by the 4 row blocks         = NR & ~3
#   0x80  rows processed so far / tail row index
# =============================================================================
        .macro  gemm

        # ---- strides ------------------------------------------------------
        leaq    0(,%r14,8), %rbp            # rbp = 8*K   = X row stride
        leaq    0(,%r13,8), %rbx            # rbx = 8*NC  = Z/Y row stride

        movq    %rbx, %rax
        andq    $-64, %rax                  # 8*(NC & ~7)
        movq    %rax, 0x70(%rsp)            # byte limit of full 8 col windows

        movq    %r12, %rax
        andq    $-4, %rax                   # NR & ~3
        movq    %rax, 0x78(%rsp)            # rows handled in 4 row blocks

        movq    $0, 0x80(%rsp)

        # =====================================================================
        #  4 rows x 8 columns tiles, accumulation over K kept in registers
        # =====================================================================
10:
        movq    0x80(%rsp), %rax
        cmpq    0x78(%rsp), %rax
        jge     20f                         # -> tail rows

        # X row0 pointer of this row block
        movq    0x80(%rsp), %rax
        imulq   %rbp, %rax
        addq    %r8, %rax
        movq    %rax, 0x58(%rsp)

        # Y row0 pointer of this row block
        movq    0x80(%rsp), %rsi
        imulq   %rbx, %rsi
        addq    %r15, %rsi

        movq    %r9, %rdx                   # Z pointer (row 0, column j0)
        xorq    %rcx, %rcx                  # byte offset of column j0

11:
        cmpq    0x70(%rsp), %rcx
        jge     12f

        # ---------------- 4x8 micro kernel --------------------------------
        vxorpd  %ymm3,  %ymm3,  %ymm3
        vxorpd  %ymm4,  %ymm4,  %ymm4
        vxorpd  %ymm5,  %ymm5,  %ymm5
        vxorpd  %ymm6,  %ymm6,  %ymm6
        vxorpd  %ymm7,  %ymm7,  %ymm7
        vxorpd  %ymm8,  %ymm8,  %ymm8
        vxorpd  %ymm9,  %ymm9,  %ymm9
        vxorpd  %ymm10, %ymm10, %ymm10

        movq    0x58(%rsp), %rax
        movq    %rdx, %r10
        movq    %r14, %r11

13:
        testq   %r11, %r11
        jz      14f

        vmovupd (%r10), %ymm1
        vmovupd 32(%r10), %ymm2

        vbroadcastsd (%rax), %ymm0
        vmulpd  %ymm1, %ymm0, %ymm13
        vaddpd  %ymm13, %ymm3, %ymm3
        vmulpd  %ymm2, %ymm0, %ymm13
        vaddpd  %ymm13, %ymm4, %ymm4

        leaq    (%rax,%rbp,1), %rdi
        vbroadcastsd (%rdi), %ymm0
        vmulpd  %ymm1, %ymm0, %ymm13
        vaddpd  %ymm13, %ymm5, %ymm5
        vmulpd  %ymm2, %ymm0, %ymm13
        vaddpd  %ymm13, %ymm6, %ymm6

        leaq    (%rax,%rbp,2), %rdi
        vbroadcastsd (%rdi), %ymm0
        vmulpd  %ymm1, %ymm0, %ymm13
        vaddpd  %ymm13, %ymm7, %ymm7
        vmulpd  %ymm2, %ymm0, %ymm13
        vaddpd  %ymm13, %ymm8, %ymm8

        leaq    (%rdi,%rbp,1), %rdi
        vbroadcastsd (%rdi), %ymm0
        vmulpd  %ymm1, %ymm0, %ymm13
        vaddpd  %ymm13, %ymm9, %ymm9
        vmulpd  %ymm2, %ymm0, %ymm13
        vaddpd  %ymm13, %ymm10, %ymm10

        addq    $8, %rax                    # X + 1 column (row 0)
        addq    %rbx, %r10                  # Z + 1 row
        decq    %r11
        jmp     13b

14:
        # ---- Y = betaY * Y + mult * acc , row 0 ---------------------------
        leaq    (%rsi,%rcx,1), %rdi
        vmovupd (%rdi), %ymm14
        vmulpd  %ymm12, %ymm14, %ymm14
        vmulpd  %ymm11, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm14, %ymm14
        vmovupd %ymm14, (%rdi)
        vmovupd 32(%rdi), %ymm14
        vmulpd  %ymm12, %ymm14, %ymm14
        vmulpd  %ymm11, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm14, %ymm14
        vmovupd %ymm14, 32(%rdi)

        # ---- row 1 -------------------------------------------------------
        leaq    (%rdi,%rbx,1), %rdi
        vmovupd (%rdi), %ymm14
        vmulpd  %ymm12, %ymm14, %ymm14
        vmulpd  %ymm11, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm14, %ymm14
        vmovupd %ymm14, (%rdi)
        vmovupd 32(%rdi), %ymm14
        vmulpd  %ymm12, %ymm14, %ymm14
        vmulpd  %ymm11, %ymm6, %ymm6
        vaddpd  %ymm6, %ymm14, %ymm14
        vmovupd %ymm14, 32(%rdi)

        # ---- row 2 -------------------------------------------------------
        leaq    (%rdi,%rbx,1), %rdi
        vmovupd (%rdi), %ymm14
        vmulpd  %ymm12, %ymm14, %ymm14
        vmulpd  %ymm11, %ymm7, %ymm7
        vaddpd  %ymm7, %ymm14, %ymm14
        vmovupd %ymm14, (%rdi)
        vmovupd 32(%rdi), %ymm14
        vmulpd  %ymm12, %ymm14, %ymm14
        vmulpd  %ymm11, %ymm8, %ymm8
        vaddpd  %ymm8, %ymm14, %ymm14
        vmovupd %ymm14, 32(%rdi)

        # ---- row 3 -------------------------------------------------------
        leaq    (%rdi,%rbx,1), %rdi
        vmovupd (%rdi), %ymm14
        vmulpd  %ymm12, %ymm14, %ymm14
        vmulpd  %ymm11, %ymm9, %ymm9
        vaddpd  %ymm9, %ymm14, %ymm14
        vmovupd %ymm14, (%rdi)
        vmovupd 32(%rdi), %ymm14
        vmulpd  %ymm12, %ymm14, %ymm14
        vmulpd  %ymm11, %ymm10, %ymm10
        vaddpd  %ymm10, %ymm14, %ymm14
        vmovupd %ymm14, 32(%rdi)

        addq    $64, %rcx                   # next 8 columns (8 * 8 bytes)
        addq    $64, %rdx
        jmp     11b

12:
        addq    $4, 0x80(%rsp)
        jmp     10b

        # =====================================================================
        #  tail rows (1..3 rows), 8 columns wide windows
        # =====================================================================
20:
        movq    0x78(%rsp), %rax
        movq    %rax, 0x80(%rsp)

21:
        movq    0x80(%rsp), %rax
        cmpq    %r12, %rax
        jge     30f

        movq    0x80(%rsp), %rax
        imulq   %rbp, %rax
        addq    %r8, %rax
        movq    %rax, 0x58(%rsp)            # X row pointer

        movq    0x80(%rsp), %rsi
        imulq   %rbx, %rsi
        addq    %r15, %rsi                  # Y row pointer

        movq    %r9, %rdx
        xorq    %rcx, %rcx

22:
        cmpq    0x70(%rsp), %rcx
        jge     23f

        # ---------------- 1x8 micro kernel --------------------------------
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %ymm4, %ymm4, %ymm4
        movq    0x58(%rsp), %rax
        movq    %rdx, %r10
        movq    %r14, %r11

24:
        testq   %r11, %r11
        jz      25f
        vbroadcastsd (%rax), %ymm0
        vmovupd (%r10), %ymm1
        vmovupd 32(%r10), %ymm2
        vmulpd  %ymm1, %ymm0, %ymm13
        vaddpd  %ymm13, %ymm3, %ymm3
        vmulpd  %ymm2, %ymm0, %ymm13
        vaddpd  %ymm13, %ymm4, %ymm4
        addq    $8, %rax
        addq    %rbx, %r10
        decq    %r11
        jmp     24b

25:
        # ---- Y = betaY * Y + mult * acc ------------------------------------
        leaq    (%rsi,%rcx,1), %rdi
        vmovupd (%rdi), %ymm14
        vmulpd  %ymm12, %ymm14, %ymm14
        vmulpd  %ymm11, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm14, %ymm14
        vmovupd %ymm14, (%rdi)
        vmovupd 32(%rdi), %ymm14
        vmulpd  %ymm12, %ymm14, %ymm14
        vmulpd  %ymm11, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm14, %ymm14
        vmovupd %ymm14, 32(%rdi)

        addq    $64, %rcx
        addq    $64, %rdx
        jmp     22b

23:
        addq    $1, 0x80(%rsp)
        jmp     21b

        # =====================================================================
        #  tail columns (the remaining < 8 columns), all rows
        # =====================================================================
30:
        movq    $0, 0x60(%rsp)              # row index

31:
        movq    0x60(%rsp), %rax
        cmpq    %r12, %rax
        jge     39f

        movq    0x60(%rsp), %rax
        imulq   %rbp, %rax
        addq    %r8, %rax
        movq    %rax, 0x58(%rsp)            # X row base

        movq    0x60(%rsp), %rsi
        imulq   %rbx, %rsi
        addq    %r15, %rsi                  # Y row base

        movq    0x70(%rsp), %rcx            # first tail column (byte offset)

32:
        cmpq    %rbx, %rcx
        jge     38f

        # ---- dot product over K ------------------------------------------
        xorps   %xmm0, %xmm0
        movq    0x58(%rsp), %rax
        leaq    (%r9,%rcx,1), %r10          # Z[k=0][j]
        movq    %r14, %r11

33:
        testq   %r11, %r11
        jz      34f
        vmovsd  (%rax), %xmm1
        vmovsd  (%r10), %xmm2
        vmulsd  %xmm2, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        addq    $8, %rax
        addq    %rbx, %r10
        decq    %r11
        jmp     33b

34:
        # ---- Y = betaY * Y + mult * acc ------------------------------------
        leaq    (%rsi,%rcx,1), %rdi
        vmovsd  (%rdi), %xmm3
        vmulsd  %xmm12, %xmm3, %xmm3
        vmulsd  %xmm11, %xmm0, %xmm0
        vaddsd  %xmm0, %xmm3, %xmm3
        vmovsd  %xmm3, (%rdi)

        addq    $8, %rcx
        jmp     32b

38:
        addq    $1, 0x60(%rsp)
        jmp     31b

39:
        .endm

# ===========================================================================
        .globl  mm2
        .type   mm2, @function
mm2:
        # ---- stack arguments (before any push) -------------------------
        movq    8(%rsp), %r10               # B
        movq    16(%rsp), %r11              # C
        movq    24(%rsp), %rax              # D

        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        subq    $0x90, %rsp

        # ---- save all arguments in a stable area ------------------------
        movq    %rdi,  0x00(%rsp)           # ni
        movq    %rsi,  0x08(%rsp)           # nj
        movq    %rdx,  0x10(%rsp)           # nk
        movq    %rcx,  0x18(%rsp)           # nl
        movq    %r8,   0x20(%rsp)           # tmp
        movq    %r9,   0x28(%rsp)           # A
        movq    %r10,  0x30(%rsp)           # B
        movq    %r11,  0x38(%rsp)           # C
        movq    %rax,  0x40(%rsp)           # D
        movsd   %xmm0, 0x48(%rsp)           # alpha
        movsd   %xmm1, 0x50(%rsp)           # beta

        movabsq $0x3ff0000000000000, %rax   # 1.0
        movq    %rax, 0x88(%rsp)

        # ---- clear tmp (scratch) so that it holds no garbage -----------
        movq    0x00(%rsp), %rax            # ni
        imulq   0x08(%rsp), %rax            # ni * nj
        movq    0x20(%rsp), %rdi            # tmp
        vxorpd  %ymm0, %ymm0, %ymm0
200:
        cmpq    $4, %rax
        jl      201f
        vmovupd %ymm0, (%rdi)
        addq    $32, %rdi
        subq    $4, %rax
        jmp     200b
201:
        testq   %rax, %rax
        jz      202f
        vmovsd  %xmm0, (%rdi)
        addq    $8, %rdi
        decq    %rax
        jmp     201b
202:

        # =====================================================================
        #  Phase 1:  tmp = alpha * (A * B)
        #     X = A (ni x nk),  Z = B (nk x nj),  Y = tmp (ni x nj)
        #     NR = ni,  NC = nj,  K = nk,  mult = alpha, betaY = 0
        # =====================================================================
        movq    0x00(%rsp), %r12            # NR = ni
        movq    0x08(%rsp), %r13            # NC = nj
        movq    0x10(%rsp), %r14            # K  = nk
        movq    0x28(%rsp), %r8             # X  = A
        movq    0x30(%rsp), %r9             # Z  = B
        movq    0x20(%rsp), %r15            # Y  = tmp

        vbroadcastsd 0x48(%rsp), %ymm11     # mult = alpha
        vxorpd  %ymm12, %ymm12, %ymm12      # betaY = 0

        gemm

        # =====================================================================
        #  Phase 2:  D = beta * D + tmp * C
        #     X = tmp (ni x nj),  Z = C (nj x nl),  Y = D (ni x nl)
        #     NR = ni,  NC = nl,  K = nj,  mult = 1.0, betaY = beta
        # =====================================================================
        movq    0x00(%rsp), %r12            # NR = ni
        movq    0x18(%rsp), %r13            # NC = nl
        movq    0x08(%rsp), %r14            # K  = nj
        movq    0x20(%rsp), %r8             # X  = tmp
        movq    0x38(%rsp), %r9             # Z  = C
        movq    0x40(%rsp), %r15            # Y  = D

        vbroadcastsd 0x88(%rsp), %ymm11     # mult = 1.0
        vbroadcastsd 0x50(%rsp), %ymm12     # betaY = beta

        gemm

        # =====================================================================
        addq    $0x90, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   mm2, .-mm2
        .section .note.GNU-stack,"",@progbits
