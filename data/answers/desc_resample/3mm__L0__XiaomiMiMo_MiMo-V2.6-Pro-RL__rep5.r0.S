# -----------------------------------------------------------------------------
# mm3:  E = A*B ;  F = C*D ;  G = E*F        (all row-major, nothing overlaps)
#
# x86-64, System V ABI, GNU assembler, AT&T syntax.
# AVX / AVX2 (256-bit) for the vector work, VEX-encoded scalar ops for the
# trailing column(s).  No external calls, all sizes come from the arguments.
#
# All three products are the same shape:
#     O(nrow x ncol) = L(nrow x K) * R(K x ncol)
# The kernel below computes output rows two at a time and vectorises over the
# columns of the output (the rows of R are contiguous, so 4 adjacent output
# columns can be accumulated with one ymm load of R per k).  Multiplication and
# addition are kept as separate instructions, so each element of the result is
# rounded exactly like the corresponding scalar C statements.  Every vector
# access stays inside the arrays (columns are grouped only in full groups of 4
# or 16, the remaining 1..3 columns are done with scalar ops), so there are no
# over-reads or over-writes.
#
# Registers used by MMK (all caller-saved, nothing external is called):
#   r10 = ncol (elements)          r11 = right/output row stride (bytes)
#   r13 = left row stride (bytes)  r15 = R base
#   rbx = pointer to current L row        r9  = pointer to current O row
#   r12 = rows still to do
#   rdx = j, rax = R pointer, rsi/r14 = L row pointers, rcx = K counter
#   ymm0/ymm1 = broadcast L elements, ymm2..9 = accumulators, ymm10 = temp
# -----------------------------------------------------------------------------

        .macro  MMK nrowX, kval, ncolX, lptr, rptr, optr

        movq    \ncolX, %r10                # ncol
        movq    \kval,  %r13                # K
        movq    \lptr,  %rbx                # L row 1 pointer
        movq    \rptr,  %r15                # R base
        movq    \optr,  %r9                 # O row 1 pointer
        movq    \nrowX, %r12                # rows left
        movq    %r13, %rax
        shlq    $3, %rax
        movq    %rax, %r13                  # left row stride, bytes
        movq    %r10, %rax
        shlq    $3, %rax
        movq    %rax, %r11                  # right/output row stride, bytes

        cmpq    $2, %r12
        jb      1f                          # only one row -> single-row path

# ---------------------------------------------------------------- 2 rows -----
2:
        leaq    (%rbx,%r13), %r8            # L row 2 pointer
        xorq    %rdx, %rdx                  # j = 0

3:                                          # 16-column blocks
        movq    %r10, %rax
        subq    %rdx, %rax
        cmpq    $16, %rax
        jb      5f
        leaq    (%r15,%rdx,8), %rax         # &R[0][j]
        leaq    (%r9,%rdx,8),  %rdi         # &O[0][j]
        movq    %rbx, %rsi                  # &L[0][0]
        movq    %r8,  %r14                  # &L[1][0]
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %ymm4, %ymm4, %ymm4
        vxorpd  %ymm5, %ymm5, %ymm5
        vxorpd  %ymm6, %ymm6, %ymm6
        vxorpd  %ymm7, %ymm7, %ymm7
        vxorpd  %ymm8, %ymm8, %ymm8
        vxorpd  %ymm9, %ymm9, %ymm9
        movq    \kval, %rcx
4:
        vbroadcastsd (%rsi), %ymm0
        vmulpd  (%rax),   %ymm0, %ymm10
        vaddpd  %ymm10, %ymm2, %ymm2
        vmulpd  32(%rax), %ymm0, %ymm10
        vaddpd  %ymm10, %ymm3, %ymm3
        vmulpd  64(%rax), %ymm0, %ymm10
        vaddpd  %ymm10, %ymm4, %ymm4
        vmulpd  96(%rax), %ymm0, %ymm10
        vaddpd  %ymm10, %ymm5, %ymm5
        vbroadcastsd (%r14), %ymm1
        vmulpd  (%rax),   %ymm1, %ymm10
        vaddpd  %ymm10, %ymm6, %ymm6
        vmulpd  32(%rax), %ymm1, %ymm10
        vaddpd  %ymm10, %ymm7, %ymm7
        vmulpd  64(%rax), %ymm1, %ymm10
        vaddpd  %ymm10, %ymm8, %ymm8
        vmulpd  96(%rax), %ymm1, %ymm10
        vaddpd  %ymm10, %ymm9, %ymm9
        addq    %r13, %rsi
        addq    %r13, %r14
        addq    %r11, %rax
        decq    %rcx
        jnz     4b
        vmovupd %ymm2, (%rdi)
        vmovupd %ymm3, 32(%rdi)
        vmovupd %ymm4, 64(%rdi)
        vmovupd %ymm5, 96(%rdi)
        vmovupd %ymm6, (%rdi,%r11)
        vmovupd %ymm7, 32(%rdi,%r11)
        vmovupd %ymm8, 64(%rdi,%r11)
        vmovupd %ymm9, 96(%rdi,%r11)
        addq    $16, %rdx
        jmp     3b

5:                                          # 4-column blocks (remainder >= 4)
        movq    %r10, %rax
        subq    %rdx, %rax
        cmpq    $4, %rax
        jb      7f
        leaq    (%r15,%rdx,8), %rax
        leaq    (%r9,%rdx,8),  %rdi
        movq    %rbx, %rsi
        movq    %r8,  %r14
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm6, %ymm6, %ymm6
        movq    \kval, %rcx
6:
        vbroadcastsd (%rsi), %ymm0
        vmulpd  (%rax), %ymm0, %ymm10
        vaddpd  %ymm10, %ymm2, %ymm2
        vbroadcastsd (%r14), %ymm1
        vmulpd  (%rax), %ymm1, %ymm10
        vaddpd  %ymm10, %ymm6, %ymm6
        addq    %r13, %rsi
        addq    %r13, %r14
        addq    %r11, %rax
        decq    %rcx
        jnz     6b
        vmovupd %ymm2, (%rdi)
        vmovupd %ymm6, (%rdi,%r11)
        addq    $4, %rdx
        jmp     5b

7:                                          # last 1..3 columns, scalar
        cmpq    %r10, %rdx
        jae     9f
        leaq    (%r15,%rdx,8), %rax
        movq    %rbx, %rsi
        movq    %r8,  %r14
        vxorpd  %xmm0, %xmm0, %xmm0
        vxorpd  %xmm1, %xmm1, %xmm1
        movq    \kval, %rcx
8:
        vmovsd  (%rsi), %xmm2
        vmulsd  (%rax), %xmm2, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0
        vmovsd  (%r14), %xmm3
        vmulsd  (%rax), %xmm3, %xmm3
        vaddsd  %xmm3, %xmm1, %xmm1
        addq    %r13, %rsi
        addq    %r13, %r14
        addq    %r11, %rax
        decq    %rcx
        jnz     8b
        vmovsd  %xmm0, (%r9,%rdx,8)
        leaq    (%r9,%r11), %rdi
        vmovsd  %xmm1, (%rdi,%rdx,8)
        incq    %rdx
        jmp     7b

9:                                          # next pair of rows
        addq    %r13, %rbx
        addq    %r13, %rbx
        addq    %r11, %r9
        addq    %r11, %r9
        subq    $2, %r12
        cmpq    $2, %r12
        jae     2b

# ---------------------------------------------------------------- 1 row ------
1:
        cmpq    $1, %r12
        jne     16f                         # nothing left
        xorq    %rdx, %rdx

10:                                         # 16-column blocks
        movq    %r10, %rax
        subq    %rdx, %rax
        cmpq    $16, %rax
        jb      12f
        leaq    (%r15,%rdx,8), %rax
        leaq    (%r9,%rdx,8),  %rdi
        movq    %rbx, %rsi
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %ymm4, %ymm4, %ymm4
        vxorpd  %ymm5, %ymm5, %ymm5
        movq    \kval, %rcx
11:
        vbroadcastsd (%rsi), %ymm0
        vmulpd  (%rax),   %ymm0, %ymm10
        vaddpd  %ymm10, %ymm2, %ymm2
        vmulpd  32(%rax), %ymm0, %ymm10
        vaddpd  %ymm10, %ymm3, %ymm3
        vmulpd  64(%rax), %ymm0, %ymm10
        vaddpd  %ymm10, %ymm4, %ymm4
        vmulpd  96(%rax), %ymm0, %ymm10
        vaddpd  %ymm10, %ymm5, %ymm5
        addq    %r13, %rsi
        addq    %r11, %rax
        decq    %rcx
        jnz     11b
        vmovupd %ymm2, (%rdi)
        vmovupd %ymm3, 32(%rdi)
        vmovupd %ymm4, 64(%rdi)
        vmovupd %ymm5, 96(%rdi)
        addq    $16, %rdx
        jmp     10b

12:                                         # 4-column blocks
        movq    %r10, %rax
        subq    %rdx, %rax
        cmpq    $4, %rax
        jb      14f
        leaq    (%r15,%rdx,8), %rax
        leaq    (%r9,%rdx,8),  %rdi
        movq    %rbx, %rsi
        vxorpd  %ymm2, %ymm2, %ymm2
        movq    \kval, %rcx
13:
        vbroadcastsd (%rsi), %ymm0
        vmulpd  (%rax), %ymm0, %ymm10
        vaddpd  %ymm10, %ymm2, %ymm2
        addq    %r13, %rsi
        addq    %r11, %rax
        decq    %rcx
        jnz     13b
        vmovupd %ymm2, (%rdi)
        addq    $4, %rdx
        jmp     12b

14:                                         # last 1..3 columns, scalar
        cmpq    %r10, %rdx
        jae     16f
        leaq    (%r15,%rdx,8), %rax
        movq    %rbx, %rsi
        vxorpd  %xmm0, %xmm0, %xmm0
        movq    \kval, %rcx
15:
        vmovsd  (%rsi), %xmm2
        vmulsd  (%rax), %xmm2, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0
        addq    %r13, %rsi
        addq    %r11, %rax
        decq    %rcx
        jnz     15b
        vmovsd  %xmm0, (%r9,%rdx,8)
        incq    %rdx
        jmp     14b

16:
        .endm

# --------------------------------------------------------------------------- 
        .text
        .p2align 4
        .globl  mm3
        .type   mm3, @function
mm3:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $56, %rsp

        # register arguments -> stack slots
        movq    %rdi, -8(%rbp)              # ni
        movq    %rsi, -16(%rbp)             # nj
        movq    %rdx, -24(%rbp)             # nk
        movq    %rcx, -32(%rbp)             # nl
        movq    %r8,  -40(%rbp)             # nm
        movq    %r9,  -48(%rbp)             # E
        # stack arguments: 16(%rbp)=A  24=B  32=F  40=C  48=D  56=G

        # ------------------------------------------------------------------
        # E (ni x nj) = A (ni x nk) * B (nk x nj)
        #   nrow = ni, K = nk, ncol = nj
        # ------------------------------------------------------------------
        MMK     -8(%rbp), -24(%rbp), -16(%rbp), 16(%rbp), 24(%rbp), -48(%rbp)

        # ------------------------------------------------------------------
        # F (nj x nl) = C (nj x nm) * D (nm x nl)
        #   nrow = nj, K = nm, ncol = nl
        # ------------------------------------------------------------------
        MMK     -16(%rbp), -40(%rbp), -32(%rbp), 40(%rbp), 48(%rbp), 32(%rbp)

        # ------------------------------------------------------------------
        # G (ni x nl) = E (ni x nj) * F (nj x nl)
        #   nrow = ni, K = nj, ncol = nl
        # ------------------------------------------------------------------
        MMK     -8(%rbp), -16(%rbp), -32(%rbp), -48(%rbp), 32(%rbp), 56(%rbp)

        vzeroupper
        addq    $56, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   mm3, .-mm3

        .section .note.GNU-stack,"",@progbits
