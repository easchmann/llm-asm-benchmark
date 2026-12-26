# ---------------------------------------------------------------------------
# mm3.S
#
#   void mm3(long ni, long nj, long nk, long nl, long nm,
#            double *E, const double *A, const double *B,
#            double *F, const double *C, const double *D, double *G)
#
#   Computes  G = (A*B)*(C*D)  via the intermediates:
#       Phase 1:  E (ni x nj) = A (ni x nk) * B (nk x nj)
#       Phase 2:  F (nj x nl) = C (nj x nm) * D (nm x nl)
#       Phase 3:  G (ni x nl) = E (ni x nj) * F (nj x nl)
#
#   All matrices are row-major, double precision.
#   GNU as / AT&T syntax, System V AMD64 ABI. Uses AVX only
#   (no AVX-512, no FMA, no other functions).
#
#   Kernel shape ("saxpy" form): for each output row i and each inner
#   index k:  dst_row += left(i,k) * right_row_k.
#   The contiguous (column) dimension is vectorized with 256-bit AVX:
#   8 doubles per iteration, then a 4-lane chunk, then scalar tail.
#
#   Fix vs. previous version: the 8-double zero-fill loop counted
#   8-double chunks but decremented its counter by 8, so it never
#   terminated when a row had >= 8 columns and wrote zeros past the end
#   of the destination buffer (SIGSEGV).  It now decrements by 1 per
#   iteration, exactly like the equivalent inner-k loop.
# ---------------------------------------------------------------------------

        .text
        .globl  mm3
        .type   mm3, @function
        .p2align 4

# KMM ID, rows, cols, icnt, dst, left, right
#   dst (rows x cols) = left (rows x icnt) * right (icnt x cols), row-major.
#
#   The register arguments are given WITHOUT the leading '%' (the macro
#   body adds it); so a call looks like:  KMM p1, rdi, rsi, rdx, rbx, r12, r13
#
#   \rows  : row countdown register        (clobbered to 0)
#   \cols  : column count register         (kept constant)
#   \icnt  : inner dimension countdown     (clobbered to 0)
#   \dst   : dst base pointer register     (advanced past dst afterwards)
#   \left  : left base pointer register    (advanced past left afterwards)
#   \right : right base pointer register   (kept constant)
#
#   Internal scratch: rax, rcx, r10, r11 and ymm0..ymm4, ymm6 only.
.macro  KMM ID, rows, cols, icnt, dst, left, right
.L\ID\()_row:
        movq    %\right, %rax                  # rax = current row of right matrix
        vxorpd  %ymm6, %ymm6, %ymm6           # ymm6 = 0

        # ---- zero current dst row (cols doubles) ----
        movq    %\dst, %r10
        movq    %\cols, %rcx
        shrq    $3, %rcx                       # number of 8-double chunks
        jz      .L\ID\()_z2
.L\ID\()_z1:
        vmovupd %ymm6, (%r10)
        vmovupd %ymm6, 32(%r10)
        addq    $64, %r10
        decq    %rcx                           # one 8-double chunk per iteration
        jnz     .L\ID\()_z1
.L\ID\()_z2:
        movq    %\cols, %rcx
        andq    $7, %rcx                       # remainder after 8-chunks
        shrq    $2, %rcx                       # number of 4-double chunks
        jz      .L\ID\()_z4
.L\ID\()_z3:
        vmovupd %ymm6, (%r10)
        addq    $32, %r10
        decq    %rcx
        jnz     .L\ID\()_z3
.L\ID\()_z4:
        movq    %\cols, %rcx
        andq    $3, %rcx                       # scalar tail lanes
        jz      .L\ID\()_z6
.L\ID\()_z5:
        vmovsd  %xmm6, (%r10)
        addq    $8, %r10
        decq    %rcx
        jnz     .L\ID\()_z5
.L\ID\()_z6:

        # ---- for each inner k: dst_row += left[k] * right_row_k ----
.L\ID\()_k0:
        vbroadcastsd (%\left), %ymm0
        movq    %\dst, %r10                    # r10 walks dst row
        movq    %rax, %r11                     # r11 walks right row
        movq    %\cols, %rcx
        shrq    $3, %rcx                       # number of 8-double chunks
        jz      .L\ID\()_k2
.L\ID\()_k1:
        vmovupd (%r11), %ymm1
        vmovupd 32(%r11), %ymm2
        vmulpd  %ymm0, %ymm1, %ymm1
        vmulpd  %ymm0, %ymm2, %ymm2
        vmovupd (%r10), %ymm3
        vmovupd 32(%r10), %ymm4
        vaddpd  %ymm1, %ymm3, %ymm3
        vaddpd  %ymm2, %ymm4, %ymm4
        vmovupd %ymm3, (%r10)
        vmovupd %ymm4, 32(%r10)
        addq    $64, %r11
        addq    $64, %r10
        decq    %rcx
        jnz     .L\ID\()_k1
.L\ID\()_k2:
        movq    %\cols, %rcx
        andq    $7, %rcx
        shrq    $2, %rcx
        jz      .L\ID\()_k4
.L\ID\()_k3:
        vmovupd (%r11), %ymm1
        vmulpd  %ymm0, %ymm1, %ymm1
        vmovupd (%r10), %ymm3
        vaddpd  %ymm1, %ymm3, %ymm3
        vmovupd %ymm3, (%r10)
        addq    $32, %r11
        addq    $32, %r10
        decq    %rcx
        jnz     .L\ID\()_k3
.L\ID\()_k4:
        movq    %\cols, %rcx
        andq    $3, %rcx
        jz      .L\ID\()_k6
.L\ID\()_k5:
        vmovsd  (%r11), %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1
        vmovsd  (%r10), %xmm3
        vaddsd  %xmm1, %xmm3, %xmm3
        vmovsd  %xmm3, (%r10)
        addq    $8, %r11
        addq    $8, %r10
        decq    %rcx
        jnz     .L\ID\()_k5
.L\ID\()_k6:
        addq    $8, %\left                     # next element of left
        leaq    (%rax,%\cols,8), %rax          # next row of right
        decq    %\icnt
        jnz     .L\ID\()_k0

        leaq    (%\dst,%\cols,8), %\dst        # next row of dst
        decq    %\rows
        jnz     .L\ID\()_row
.endm

# ---------------------------------------------------------------------------
# Entry:  rdi=ni rsi=nj rdx=nk rcx=nl r8=nm r9=E
#         [rsp+8]=A [rsp+16]=B [rsp+24]=F [rsp+32]=C [rsp+40]=D [rsp+48]=G
# (stack args are at entry_rsp+8 .. +56; after 6 pushes + 80 sub they sit
#  at rsp+136 .. rsp+184)
# ---------------------------------------------------------------------------
mm3:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $80, %rsp

        # spill scalar arguments (stack args now start at rsp+136)
        movq    %rdi, 0(%rsp)                  # ni
        movq    %rsi, 8(%rsp)                  # nj
        movq    %rdx, 16(%rsp)                 # nk
        movq    %rcx, 24(%rsp)                 # nl
        movq    %r8,  32(%rsp)                 # nm
        movq    %r9,  56(%rsp)                 # save E base
        movq    %r9,  %rbx                     # E (dst of phase 1)
        movq    136(%rsp), %r12                # A
        movq    144(%rsp), %r13                # B
        movq    152(%rsp), %r14                # F
        movq    160(%rsp), %rax
        movq    %rax, 40(%rsp)                 # C
        movq    168(%rsp), %rax
        movq    %rax, 48(%rsp)                 # D
        movq    176(%rsp), %rax
        movq    %rax, 64(%rsp)                 # G

        # ---- Phase 1: E (ni x nj) = A (ni x nk) * B (nk x nj) ----
        KMM     p1, rdi, rsi, rdx, rbx, r12, r13

        # ---- Phase 2: F (nj x nl) = C (nj x nm) * D (nm x nl) ----
        movq    8(%rsp),  %rdi                 # rows = nj
        movq    24(%rsp), %rsi                 # cols = nl
        movq    32(%rsp), %r8                  # inner = nm
        movq    40(%rsp), %r12                 # left  = C
        movq    48(%rsp), %r13                 # right = D
        KMM     p2, rdi, rsi, r8,  r14, r12, r13

        # ---- Phase 3: G (ni x nl) = E (ni x nj) * F (nj x nl) ----
        movq    0(%rsp),  %rdi                 # rows = ni
        movq    24(%rsp), %rsi                 # cols = nl
        movq    8(%rsp),  %r8                  # inner = nj
        movq    56(%rsp), %r12                 # left  = E (base saved above)
        movq    152(%rsp), %r13                # right = F (base reloaded)
        movq    64(%rsp), %r15                 # dst   = G
        KMM     p3, rdi, rsi, r8,  r15, r12, r13

        vzeroupper
        addq    $80, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   mm3, .-mm3
        .section .note.GNU-stack,"",@progbits
