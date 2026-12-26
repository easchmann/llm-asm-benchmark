#
#  void mm3(long ni, long nj, long nk, long nl, long nm,
#           double *E, const double *A, const double *B,
#           double *F, const double *C, const double *D, double *G)
#
#  E = A*B   (ni x nk) * (nk x nj) -> (ni x nj)
#  F = C*D   (nj x nm) * (nm x nl) -> (nj x nl)
#  G = E*F   (ni x nj) * (nj x nl) -> (ni x nl)
#
#  All matrices are row-major.  Nothing but this file is used: no calls,
#  no libraries, only SSE2 / AVX / AVX2 instructions.
#
        .text

# ---------------------------------------------------------------------------
#  Kernel:  C = A * B    with A = nr x nk, B = nk x nc, C = nr x nc
#
#  On entry:  rdi = nr   rsi = nk   rdx = nc   rcx = A   r8 = B   r9 = C
#  Clobbered: rax, rcx, rdi, r8, r9, r10, r11, rbp, ymm0-3 / xmm0-3
#
#  Layout of the loops:  for i { zero C-row ; for k { a = A[i][k] ;
#                                                  C-row += a * B-row k } }
#  The innermost loop works on 4 doubles per AVX2 step, scalar after that.
#  The k-loop is summation in increasing k order for every j, so the result
#  is bit-identical to the straightforward scalar C implementation.
# ---------------------------------------------------------------------------
        .macro  MMP_KERNEL
        vxorpd  %ymm0, %ymm0, %ymm0          # zero vector for the C rows
        movq    %rdi, %rbp                   # rbp = row counter (i)

9:      /************* zero the current C row *************/
        xorl    %r11d, %r11d
        movq    %rdx, %rdi
        shrq    $2, %rdi                     # nc / 4
        testq   %rdi, %rdi
        jz      2f
1:      vmovupd %ymm0, (%r9,%r11,8)
        addq    $4, %r11
        decq    %rdi
        jnz     1b
2:      cmpq    %rdx, %r11                   # tail: 0..3 elements
        jae     4f
3:      vmovsd  %xmm0, (%r9,%r11,8)
        addq    $1, %r11
        cmpq    %rdx, %r11
        jb      3b

4:      /************* k loop *************/
        movq    %r8, %r10                    # r10 = current row of B
        movq    %rsi, %rax                   # rax = inner counter (k)
5:      vbroadcastsd (%rcx), %ymm1           # a = A[i][k]   (4 copies)
        addq    $8, %rcx                     # next element of the A row

        xorl    %r11d, %r11d
        movq    %rdx, %rdi
        shrq    $2, %rdi
        testq   %rdi, %rdi
        jz      7f
6:      vmovupd (%r10,%r11,8), %ymm2         # B[k][j .. j+3]
        vmovupd (%r9,%r11,8),  %ymm3         # C[i][j .. j+3]
        vmulpd  %ymm1, %ymm2, %ymm2
        vaddpd  %ymm3, %ymm2, %ymm2
        vmovupd %ymm2, (%r9,%r11,8)
        addq    $4, %r11
        decq    %rdi
        jnz     6b
7:      cmpq    %rdx, %r11                   # scalar tail
        jae     8f
        vmovsd  (%r10,%r11,8), %xmm2
        vmovsd  (%r9,%r11,8),  %xmm3
        vmulsd  %xmm1, %xmm2, %xmm2
        vaddsd  %xmm3, %xmm2, %xmm2
        vmovsd  %xmm2, (%r9,%r11,8)
        addq    $1, %r11
        jmp     7b

8:      leaq    (%r10,%rdx,8), %r10          # next row of B
        decq    %rax
        jnz     5b

        /************* next row of C *************/
        leaq    (%r9,%rdx,8), %r9
        decq    %rbp
        jnz     9b
        .endm

# ---------------------------------------------------------------------------
        .globl  mm3
        .type   mm3, @function
        .p2align 4
mm3:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        pushq   %rbp
        subq    $8, %rsp                     # single scratch slot (E),
                                             # rsp stays 16-byte aligned

        movq    %rdi, %r12                   # ni
        movq    %rsi, %r13                   # nj
        movq    %rdx, %r14                   # nk
        movq    %rcx, %r15                   # nl
        movq    %r8,  %rbx                   # nm
        movq    %r9,  (%rsp)                 # save E

        # ---- E = A * B :  (ni x nk)(nk x nj) -> (ni x nj) ----
        movq    %r12, %rdi                   # nr = ni
        movq    %r14, %rsi                   # nk
        movq    %r13, %rdx                   # nc = nj
        movq    64(%rsp), %rcx               # A
        movq    72(%rsp), %r8                # B
        movq    (%rsp), %r9                  # E
        MMP_KERNEL

        # ---- F = C * D :  (nj x nm)(nm x nl) -> (nj x nl) ----
        movq    %r13, %rdi                   # nr = nj
        movq    %rbx, %rsi                   # nk = nm
        movq    %r15, %rdx                   # nc = nl
        movq    88(%rsp), %rcx               # C
        movq    96(%rsp), %r8                # D
        movq    80(%rsp), %r9                # F
        MMP_KERNEL

        # ---- G = E * F :  (ni x nj)(nj x nl) -> (ni x nl) ----
        movq    %r12, %rdi                   # nr = ni
        movq    %r13, %rsi                   # nk = nj
        movq    %r15, %rdx                   # nc = nl
        movq    (%rsp), %rcx                 # E
        movq    80(%rsp), %r8                # F
        movq    104(%rsp), %r9               # G
        MMP_KERNEL

        vzeroupper

        addq    $8, %rsp
        popq    %rbp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   mm3, .-mm3

        .section .note.GNU-stack,"",@progbits
