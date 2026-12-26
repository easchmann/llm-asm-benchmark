# ---------------------------------------------------------------------------
# atax -- PolyBench-style kernel:
#
#   for (long j = 0; j < n; j++) y[j] = 0.0;
#   for (long i = 0; i < m; i++) {
#       tmp[i] = 0.0;
#       for (long j = 0; j < n; j++) tmp[i] += A[i*n + j] * x[j];
#       for (long j = 0; j < n; j++) y[j] += A[i * n + j] * tmp[i];
#   }
#
# void atax(long m, long n, const double *A, const double *x,
#           double *y, double *tmp)
#
# GNU assembler, AT&T syntax, System V AMD64 ABI, Linux.
# Only SSE2/AVX/AVX2 instructions are used (no AVX-512),
# and the function calls no other function.
#
# Callee-saved registers rbx, rbp, r12, r13, r14, r15 are pushed in that
# order and popped in the exact reverse order (r15, r14, r13, r12, rbp,
# rbx) so every callee-saved register is restored correctly.
# ---------------------------------------------------------------------------

        .text
        .p2align 4
        .globl  atax
        .type   atax, @function

# Argument mapping on entry (System V): rdi=m rsi=n rdx=A rcx=x r8=y r9=tmp
#
# Internal registers:
#   rbx = n*8 (bytes per row)    rbp = y + n*8   (end of y)
#   r12 = x + n*8 (end of x)     r13 = rows left (counts down from m)
#   r14 = y base                 r15 = running pointer into tmp
#   rcx = x base (kept)          rdx = running pointer to row i of A
#   r10, r11, rax = loop temporaries
#   xmm/ymm0-6 = math registers (all caller-saved, nothing else saved here)

atax:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rsi, %rbx
        shlq    $3, %rbx               # rbx = n * 8 bytes
        movq    %rdi, %r13             # r13 = m
        movq    %r8,  %r14             # r14 = y
        leaq    (%r14, %rbx), %rbp     # rbp = one past the end of y
        leaq    (%rcx, %rbx), %r12     # r12 = one past the end of x
        movq    %r9,  %r15             # r15 = &tmp[0]
        # rdx keeps the running base of the current row of A

        # ---------------------- y[j] = 0.0 for all j ----------------------
        vpxor   %xmm0, %xmm0, %xmm0    # ymm0 = 0 (VEX form zeroes all 256 bits)
        movq    %r14, %r10
.Lzero_vec:
        leaq    32(%r10), %rax
        cmpq    %rbp, %rax
        ja      .Lzero_tail
        vmovupd %ymm0, (%r10)          # zero 4 doubles
        addq    $32, %r10
        jmp     .Lzero_vec
.Lzero_tail:
        cmpq    %rbp, %r10
        jae     .Lzero_done
        vmovsd  %xmm0, (%r10)          # zero 1 double
        addq    $8, %r10
        jmp     .Lzero_tail
.Lzero_done:

        testq   %r13, %r13             # nothing to accumulate if m == 0
        je      .Ldone

        .p2align 4
.Lrow_loop:
        # ---------------- tmp[i] = sum_j A[i][j] * x[j] ----------------
        vpxor   %xmm0, %xmm0, %xmm0    # acc0 = 0
        vpxor   %xmm1, %xmm1, %xmm1    # acc1 = 0
        movq    %rcx, %r10             # r10 walks x
        movq    %rdx, %r11             # r11 walks row i of A
.Ldot_vec8:
        leaq    64(%r10), %rax
        cmpq    %r12, %rax
        ja      .Ldot_vec4
        vmovupd (%r10), %ymm2          # x[j .. j+3]
        vmulpd  (%r11), %ymm2, %ymm2   # * A[i][j .. j+3]
        vaddpd  %ymm2, %ymm0, %ymm0
        vmovupd 32(%r10), %ymm2        # x[j+4 .. j+7]
        vmulpd  32(%r11), %ymm2, %ymm2
        vaddpd  %ymm2, %ymm1, %ymm1
        addq    $64, %r10
        addq    $64, %r11
        jmp     .Ldot_vec8
.Ldot_vec4:
        leaq    32(%r10), %rax
        cmpq    %r12, %rax
        ja      .Ldot_hsum
        vmovupd (%r10), %ymm2
        vmulpd  (%r11), %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        addq    $32, %r10
        addq    $32, %r11
        jmp     .Ldot_vec4
.Ldot_hsum:
        vextractf128 $1, %ymm0, %xmm2  # horizontal sum of acc0
        vaddpd  %xmm2, %xmm0, %xmm0
        vhaddpd %xmm0, %xmm0, %xmm6
        vextractf128 $1, %ymm1, %xmm2  # horizontal sum of acc1
        vaddpd  %xmm2, %xmm1, %xmm1
        vhaddpd %xmm1, %xmm1, %xmm2
        vaddsd  %xmm2, %xmm6, %xmm6    # xmm6[63:0] = dot product
.Ldot_scalar:
        cmpq    %r12, %r10             # scalar remainder (0..3 elements)
        jae     .Ldot_store
        vmovsd  (%r10), %xmm2
        vmulsd  (%r11), %xmm2, %xmm2
        vaddsd  %xmm2, %xmm6, %xmm6
        addq    $8, %r10
        addq    $8, %r11
        jmp     .Ldot_scalar
.Ldot_store:
        vmovsd  %xmm6, (%r15)          # tmp[i] = dot product
        vbroadcastsd (%r15), %ymm4     # ymm4 = tmp[i] in every lane

        # ---------------- y[j] += A[i][j] * tmp[i] ----------------
        movq    %r14, %r10             # r10 walks y
        movq    %rdx, %r11             # r11 walks row i of A
.Lupd_vec8:
        .p2align 4
.Lupd_vec8_top:
        leaq    64(%r10), %rax
        cmpq    %rbp, %rax
        ja      .Lupd_vec4
        vmulpd  (%r11), %ymm4, %ymm2   # A[i][j .. j+3] * tmp[i]
        vmovupd (%r10), %ymm3          # y[j .. j+3]
        vaddpd  %ymm2, %ymm3, %ymm3
        vmovupd %ymm3, (%r10)
        vmulpd  32(%r11), %ymm4, %ymm2
        vmovupd 32(%r10), %ymm3
        vaddpd  %ymm2, %ymm3, %ymm3
        vmovupd %ymm3, 32(%r10)
        addq    $64, %r10
        addq    $64, %r11
        jmp     .Lupd_vec8_top
.Lupd_vec4:
        leaq    32(%r10), %rax
        cmpq    %rbp, %rax
        ja      .Lupd_scalar
        vmulpd  (%r11), %ymm4, %ymm2
        vmovupd (%r10), %ymm3
        vaddpd  %ymm2, %ymm3, %ymm3
        vmovupd %ymm3, (%r10)
        addq    $32, %r10
        addq    $32, %r11
        jmp     .Lupd_vec4
.Lupd_scalar:
        cmpq    %rbp, %r10             # scalar remainder (0..3 elements)
        jae     .Lupd_done
        vmulsd  (%r11), %xmm4, %xmm2   # A[i][j] * tmp[i]
        vmovsd  (%r10), %xmm3          # y[j]
        vaddsd  %xmm2, %xmm3, %xmm3
        vmovsd  %xmm3, (%r10)
        addq    $8, %r10
        addq    $8, %r11
        jmp     .Lupd_scalar
.Lupd_done:
        addq    %rbx, %rdx             # advance A to the next row
        addq    $8, %r15               # advance tmp pointer
        decq    %r13
        jnz     .Lrow_loop

.Ldone:
        vzeroupper
        # Pop in the exact reverse order of the pushes:
        # pushed rbx, rbp, r12, r13, r14, r15 -> pop r15...rbx.
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   atax, .-atax
        .section .note.GNU-stack, "", @progbits
