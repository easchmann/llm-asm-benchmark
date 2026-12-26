# void mm3(long ni, long nj, long nk, long nl, long nm, double *E,
#          const double *A, const double *B, double *F,
#          const double *C, const double *D, double *G)
#
# Computes E = A*B (ni x nj), F = C*D (nj x nl), G = E*F (ni x nl).
# Each product row is accumulated in place with a vectorized
# saxpy-style kernel over the right-hand operand rows.
#
# GNU assembler, AT&T syntax, System V AMD64 ABI.

    .text
    .globl mm3
    .type  mm3, @function
mm3:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq  $48, %rsp

    # ------------------------------------------------------------------
    # Argument capture.
    # Stack args (entry rsp): A [+8] B [+16] F [+24] C [+32] D [+40] G [+48]
    # After 6 pushes + sub $48: rsp = entry_rsp - 96, so add 104..144.
    # Locals: [0]=B [8]=nm [16]=nj [24]=nl [32]=ni [40]=E
    # ------------------------------------------------------------------
    movq %rdi, %rbx            # ni
    movq %rbx, 32(%rsp)
    movq %rsi, %r14            # nj
    movq %rsi, 16(%rsp)
    movq %rdx, %r15            # nk
    movq %rcx, 24(%rsp)        # nl
    movq %r8, 8(%rsp)          # nm
    movq %r9, %rbp             # E
    movq %r9, 40(%rsp)
    movq 104(%rsp), %r13       # A
    movq 112(%rsp), %rax       # B
    movq %rax, 0(%rsp)

    # ==================================================================
    # Block 1: E = A * B      (ni x nk) * (nk x nj)
    #   for each row i: zero E row, then E_row += A[i][k] * B_row_k
    # ==================================================================
    xorl %r12d, %r12d          # i = 0
.Lb1i:
    movq %r12, %rax
    imulq %r14, %rax           # i * nj
    leaq (%rbp,%rax,8), %rsi   # current E row
    movq %rsi, %rdi
    movq %r14, %rcx
    xorl %eax, %eax
    rep stosq                  # zero E row (nj doubles)

    movq %r12, %rax
    imulq %r15, %rax           # i * nk
    leaq (%r13,%rax,8), %rdi   # current A row (scalar source)
    movq 0(%rsp), %r8          # current B row = B base
    movq %r15, %rcx            # k = nk
.Lb1k:
    vbroadcastsd (%rdi), %ymm0
    addq $8, %rdi
    movq %rsi, %r10            # dest = E row
    movq %r8, %r11             # src  = B row
    leaq (%r8,%r14,8), %r8
    movq %r14, %rax            # len = nj
    call .Lkern
    decq %rcx
    jnz .Lb1k
    incq %r12
    decq %rbx
    jnz .Lb1i

    # ==================================================================
    # Block 2: F = C * D      (nj x nm) * (nm x nl)
    # ==================================================================
    movq 24(%rsp), %r14        # nl
    movq 16(%rsp), %rbx        # nj
    movq 136(%rsp), %r15       # D base
    movq 128(%rsp), %r13       # C base
    movq 120(%rsp), %rbp       # F base
    xorl %r12d, %r12d
.Lb2i:
    movq %r12, %rax
    imulq %r14, %rax           # i * nl
    leaq (%rbp,%rax,8), %rsi   # current F row
    movq %rsi, %rdi
    movq %r14, %rcx
    xorl %eax, %eax
    rep stosq                  # zero F row (nl doubles)

    movq %r12, %rax
    imulq 8(%rsp), %rax        # i * nm
    leaq (%r13,%rax,8), %rdi   # current C row
    movq %r15, %r8             # current D row = D base
    movq 8(%rsp), %rcx         # k = nm
.Lb2k:
    vbroadcastsd (%rdi), %ymm0
    addq $8, %rdi
    movq %rsi, %r10
    movq %r8, %r11
    leaq (%r8,%r14,8), %r8
    movq %r14, %rax            # len = nl
    call .Lkern
    decq %rcx
    jnz .Lb2k
    incq %r12
    decq %rbx
    jnz .Lb2i

    # ==================================================================
    # Block 3: G = E * F      (ni x nj) * (nj x nl)
    # ==================================================================
    movq 120(%rsp), %r15       # F base
    movq 144(%rsp), %r13       # G base
    movq 40(%rsp), %rbp        # E base
    movq 24(%rsp), %r14        # nl
    movq 32(%rsp), %rbx        # ni
    xorl %r12d, %r12d
.Lb3i:
    movq %r12, %rax
    imulq %r14, %rax           # i * nl
    leaq (%r13,%rax,8), %r9    # current G row
    movq %r9, %rdi
    movq %r14, %rcx
    xorl %eax, %eax
    rep stosq                  # zero G row (nl doubles)

    movq %r12, %rax
    imulq 16(%rsp), %rax       # i * nj
    leaq (%rbp,%rax,8), %rsi   # current E row (scalar source)
    movq %r15, %r8             # current F row = F base
    movq 16(%rsp), %rcx        # k = nj
.Lb3k:
    vbroadcastsd (%rsi), %ymm0
    addq $8, %rsi
    movq %r9, %r10             # dest = G row
    movq %r8, %r11             # src  = F row
    leaq (%r8,%r14,8), %r8
    movq %r14, %rax            # len = nl
    call .Lkern
    decq %rcx
    jnz .Lb3k
    incq %r12
    decq %rbx
    jnz .Lb3i

    vzeroupper
    addq $48, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
    .size mm3, .-mm3

# ----------------------------------------------------------------------
# .Lkern : *p10 += broadcast(*ymm0) * *p11, elementwise, for rax doubles
#   Uses an unaligned 8x-double AVX loop (two ymm pairs) plus a scalar
#   remainder, so it never writes past the end of a row for any length.
#   Inputs : %r10 = dest, %r11 = src, %rax = length, %ymm0 = broadcast
#   Clobbers: %rax, %rdx, %r10, %r11, %ymm0-%ymm6
# ----------------------------------------------------------------------
.Lkern:
    movq %rax, %rdx
    andq $7, %rdx              # remainder count (0..7)
    shrq $3, %rax              # full 8-double groups
    testq %rax, %rax
    jz  .Lk_tail
.Lk_vec:
    vmovupd (%r10), %ymm1
    vmovupd 32(%r10), %ymm2
    vmovupd (%r11), %ymm3
    vmovupd 32(%r11), %ymm4
    vmulpd %ymm0, %ymm3, %ymm5
    vmulpd %ymm0, %ymm4, %ymm6
    vaddpd %ymm5, %ymm1, %ymm1
    vaddpd %ymm6, %ymm2, %ymm2
    vmovupd %ymm1, (%r10)
    vmovupd %ymm2, 32(%r10)
    addq $64, %r10
    addq $64, %r11
    decq %rax
    jnz .Lk_vec
.Lk_tail:
    testq %rdx, %rdx
    jz  .Lk_done
.Lk_sca:
    vmovsd (%r10), %xmm1
    vmovsd (%r11), %xmm2
    vmulpd %xmm2, %xmm0, %xmm3
    vaddpd %xmm3, %xmm1, %xmm1
    vmovsd %xmm1, (%r10)
    addq $8, %r10
    addq $8, %r11
    decq %rdx
    jnz .Lk_sca
.Lk_done:
    ret
