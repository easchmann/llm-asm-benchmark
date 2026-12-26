# mm3.S -- G = (A*B) * (C*D) for row-major double precision matrices.
#
#   A : ni x nk (input)      B : nk x nj (input)
#   C : nj x nm (input)      D : nm x nl (input)
#   E = A*B -> ni x nj       (scratch; final contents not checked)
#   F = C*D -> nj x nl       (scratch; final contents not checked)
#   G = E*F -> ni x nl       (result)
#
# GNU assembler, AT&T syntax, System V x86-64 Linux.
# Uses AVX (256-bit floating point).  No AVX-512, no FMA3, no calls.
# All matrix accesses are unaligned-safe (no alignment assumptions).

        .text
        .p2align 4
        .globl  mm3
        .type   mm3, @function

# ---------------------------------------------------------------------------
# MULT dest, a, b, m, n, k   -- expanded inline three times below.
#
#     dest[m][n] = a[m][k] * b[k][n]
#
# Row-major addressing (8 bytes/element):
#   dest row stride = n,  b row stride = n,  a row stride = k.
#
# Register map:
#   %rbx  rows m          %r12 n           %r13 k
#   %r8   n*8 (dest & b row stride in bytes)
#   %r9   b base          %r10 (n & ~3)*8 (vector part width in bytes)
#   %r14  current dest row pointer   %r15 current a row pointer
#   scratch: %rax %rcx %rsi %rdi, xmm0/xmm1/xmm3, ymm0..ymm6
#
# Per row: 4-column chunks are accumulated with vector loops (two
# independent accumulators on even/odd k to break the dependency chain),
# remaining columns (< 4) are handled by a scalar dot product.
# ---------------------------------------------------------------------------
        .macro  MULT dest, a, b, m, n, k
        mov     \m, %rbx
        mov     \n, %r12
        mov     \k, %r13
        mov     \dest, %r14
        mov     \a, %r15
        mov     \b, %r9
        mov     %r12, %r8
        shl     $3, %r8              # n * 8 bytes (row stride of dest and b)
        mov     %r12, %r10
        and     $-4, %r10            # n4 = n - (n mod 4) columns
        shl     $3, %r10             # ... in bytes

.Lrow_\@:
        xor     %ecx, %ecx           # byte offset of current 4-column chunk
.Lchunk_\@:
        cmp     %r10, %rcx
        jae     .Lvtail_\@           # vector chunks of this row done
        # ---- one 4-column chunk:  acc = sum_k a[i][k] * b[k][chunk] ----
        vxorpd  %xmm0, %xmm0, %xmm0  # accE (even k)
        vxorpd  %xmm4, %xmm4, %xmm4  # accO (odd k)
        mov     %r15, %rdi           # walks a's row
        lea     (%r9,%rcx), %rsi     # walks b's rows at chunk offset
        mov     %r13, %rax
        shr     $1, %rax             # floor(k/2) pairs of k steps
        je      .Lcombin_\@
.Lkp_\@:
        vbroadcastsd (%rdi), %ymm1   # a[i][2t]
        vbroadcastsd 8(%rdi), %ymm5  # a[i][2t+1]
        vmovupd (%rsi), %ymm2        # b[2t][chunk]
        vmovupd (%rsi,%r8), %ymm6    # b[2t+1][chunk]
        vmulpd  %ymm1, %ymm2, %ymm3
        vaddpd  %ymm3, %ymm0, %ymm0
        vmulpd  %ymm5, %ymm6, %ymm3
        vaddpd  %ymm3, %ymm4, %ymm4
        add     $16, %rdi
        lea     (%rsi,%r8,2), %rsi   # advance two b rows
        dec     %rax
        jne     .Lkp_\@
.Lcombin_\@:
        vaddpd  %ymm4, %ymm0, %ymm0  # accE + accO
        test    $1, %r13
        je      .Lvst_\@
        vbroadcastsd (%rdi), %ymm1   # leftover odd k step
        vmovupd (%rsi), %ymm2
        vmulpd  %ymm1, %ymm2, %ymm3
        vaddpd  %ymm3, %ymm0, %ymm0
.Lvst_\@:
        vmovupd %ymm0, (%r14,%rcx)   # store chunk of dest row
        add     $32, %rcx
        jmp     .Lchunk_\@
.Lvtail_\@:
        mov     %r10, %rsi           # byte offset of first tail column
.Ltj_\@:
        cmp     %r8, %rsi
        jae     .Lrdone_\@           # no tail columns left
        vxorpd  %xmm0, %xmm0, %xmm0  # scalar dot product
        mov     %r15, %rdi
        lea     (%r9,%rsi), %rcx     # walks b's rows at column j
        mov     %r13, %rax
.Ltk_\@:
        vmovsd  (%rdi), %xmm1        # a[i][t]
        vmulsd  (%rcx), %xmm1, %xmm1 # * b[t][j]
        vaddsd  %xmm1, %xmm0, %xmm0
        add     $8, %rdi
        add     %r8, %rcx
        dec     %rax
        jne     .Ltk_\@
        vmovsd  %xmm0, (%r14,%rsi)   # dest[i][j]
        add     $8, %rsi
        jmp     .Ltj_\@
.Lrdone_\@:
        add     %r8, %r14            # advance dest row
        lea     (%r15,%r13,8), %r15  # advance a row
        dec     %rbx
        jne     .Lrow_\@
        .endm

# ---------------------------------------------------------------------------
# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B, double *F,
#          const double *C, const double *D, double *G)
#
# args:  ni %rdi, nj %rsi, nk %rdx, nl %rcx, nm %r8, E %r9
# stack: A(%rbp+16) B(+24) F(+32) C(+40) D(+48) G(+56)
#
# frame:  0(%rsp)=ni  8=nj  16=nk  24=nl  32=nm  40=E
# ---------------------------------------------------------------------------
mm3:
        push    %rbp
        mov     %rsp, %rbp
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $56, %rsp            # scratch for sizes and E pointer

        mov     %rdi, 0(%rsp)        # ni
        mov     %rsi, 8(%rsp)        # nj
        mov     %rdx, 16(%rsp)       # nk
        mov     %rcx, 24(%rsp)       # nl
        mov     %r8,  32(%rsp)       # nm
        mov     %r9,  40(%rsp)       # E

        # E(ni x nj) = A(ni x nk) * B(nk x nj)
        MULT    40(%rsp), 16(%rbp), 24(%rbp), 0(%rsp), 8(%rsp), 16(%rsp)

        # F(nj x nl) = C(nj x nm) * D(nm x nl)
        MULT    32(%rbp), 40(%rbp), 48(%rbp), 8(%rsp), 24(%rsp), 32(%rsp)

        # G(ni x nl) = E(ni x nj) * F(nj x nl)
        MULT    56(%rbp), 40(%rsp), 32(%rbp), 0(%rsp), 24(%rsp), 8(%rsp)

        vzeroupper
        lea     -40(%rbp), %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        pop     %rbp
        ret

        .size   mm3, .-mm3

        .section .note.GNU-stack,"",@progbits
