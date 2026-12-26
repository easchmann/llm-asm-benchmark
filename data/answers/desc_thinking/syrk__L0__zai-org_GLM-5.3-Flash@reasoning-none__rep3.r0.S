# =====================================================================
# void syrk(long n, long m, double alpha, double beta,
#           double *C, const double *A)
#
#   for (i = 0; i < n; i++) {
#       for (j = 0; j <= i; j++) C[i*n+j] *= beta;
#       for (k = 0; k < m; k++)
#           for (j = 0; j <= i; j++)
#               C[i*n+j] += alpha * A[i*m+k] * A[j*m+k];
#   }
#
# The implementation performs exactly the same sequence of rounded
# operations on every element (beta multiply first, then the k terms in
# increasing k order, each product rounded before the add), so results
# are bit-identical to the scalar reference.  Vectorization is over j
# (independent lanes); A[j*m+k] is fetched with an AVX2 qword gather
# (stride m).  Stores only ever touch j <= i (masked tail stores).
#
# GNU assembler, AT&T syntax, System V AMD64, Linux.  Leaf function.
# Uses only SSE2-class/AVX/AVX2 instructions (VEX, no AVX-512).
# =====================================================================

    .text
    .globl syrk
    .type  syrk, @function
    .p2align 4
syrk:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r10              # n
    movq    %rsi, %rbx              # m
    movq    %rdx, %r12              # C base
    movq    %rcx, %r13              # A base

    vbroadcastsd %xmm0, %ymm8       # alpha in all lanes
    vbroadcastsd %xmm1, %ymm9       # beta  in all lanes

    movq    %rbx, %rcx
    shlq    $4, %rcx                # 16*m
    vmovq   %rcx, %xmm5
    vpbroadcastq %xmm5, %ymm7       # ymm7 = 16*m (per-block index step)

    vpxor   %ymm14, %ymm14, %ymm14
    vcmpeqpd %ymm14, %ymm14, %ymm14 # ymm14 = all ones (full gather mask)

    leaq    (%r13,%rbx,8), %r11     # r11 = A + 8*m : k-loop end sentinel

    xorl    %r14d, %r14d            # i = 0
.Lrowloop:
    cmpq    %r10, %r14
    jae     .Ldone

    # r15 = C + i*n (row base), r9 = A + i*m (row i of A)
    movq    %r14, %rax
    imulq   %r10, %rax
    leaq    (%r12,%rax,8), %r15
    movq    %r14, %rax
    imulq   %rbx, %rax
    leaq    (%r13,%rax,8), %r9

    # ---------- C[i*n + j] *= beta   for j = 0 .. i ----------
    leaq    1(%r14), %rdi           # count = i+1
    movq    %r15, %rsi
.Lbvec:
    cmpq    $4, %rdi
    jb      .Lbsca
    vmovupd (%rsi), %ymm5
    vmulpd  %ymm9, %ymm5, %ymm5
    vmovupd %ymm5, (%rsi)
    addq    $32, %rsi
    subq    $4, %rdi
    jmp     .Lbvec
.Lbsca:
    testq   %rdi, %rdi
    jz      .Lupd
.Lbsloop:
    vmulsd  (%rsi), %xmm9, %xmm5    # xmm5 = beta * C[i][j]
    vmovsd  %xmm5, (%rsi)
    addq    $8, %rsi
    subq    $1, %rdi
    jnz     .Lbsloop

    # ---------- rank-m update of row i ----------
.Lupd:
    # rebuild 4*m step; clobbered by previous row's tail-mask use
    vpsrlq  $2, %ymm7, %ymm6        # ymm6 = 4*m
    # I0..I3 = element offsets (j*m) for j = 0..15
    vpxor   %xmm10, %xmm10, %xmm10
    movq    %rbx, %rcx              # 1*m
    vpinsrq $1, %rcx, %xmm10, %xmm10
    vpxor   %xmm11, %xmm11, %xmm11
    leaq    (%rbx,%rbx), %rcx       # 2*m
    vpinsrq $0, %rcx, %xmm11, %xmm11
    leaq    (%rbx,%rbx,2), %rcx     # 3*m
    vpinsrq $1, %rcx, %xmm11, %xmm11
    vinserti128 $1, %xmm11, %ymm10, %ymm10   # I0 = {0,1,2,3}*m
    vpaddq  %ymm6, %ymm10, %ymm11   # I1 = {4..7}*m
    vpaddq  %ymm6, %ymm11, %ymm12   # I2 = {8..11}*m
    vpaddq  %ymm6, %ymm12, %ymm13   # I3 = {12..15}*m
    # ymm6 becomes the {0,1,2,3} lane counter used by tail mask builds
    vmovdqa .Lqv0123(%rip), %ymm6

    leaq    1(%r14), %rdi           # count = i+1
    shrq    $4, %rdi                # number of full 16-element blocks
    movq    %r15, %rsi              # block walk pointer
    testq   %rdi, %rdi
    jz      .Ltail

.Lblock:
    # load 16 C values (already beta-scaled) into accumulators
    vmovupd   (%rsi), %ymm0
    vmovupd 32(%rsi), %ymm1
    vmovupd 64(%rsi), %ymm2
    vmovupd 96(%rsi), %ymm3
    movq    %r13, %rax              # gather base = A + 8*k
    movq    %r9,  %r8               # t source   = A + i*m + k
.Lkloop:
    vmulsd  (%r8), %xmm8, %xmm15    # t = alpha * A[i*m+k]
    vbroadcastsd %xmm15, %ymm4      # B = t (all lanes)
    vmovdqa %ymm14, %ymm5           # mask = ones (mask==dest idiom)
    vgatherqpd %ymm5, (%rax,%ymm10,8), %ymm5  # A[j*m+k], j = 0..3
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    vmovdqa %ymm14, %ymm5
    vgatherqpd %ymm5, (%rax,%ymm11,8), %ymm5  # j = 4..7
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1
    vmovdqa %ymm14, %ymm5
    vgatherqpd %ymm5, (%rax,%ymm12,8), %ymm5  # j = 8..11
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2
    vmovdqa %ymm14, %ymm5
    vgatherqpd %ymm5, (%rax,%ymm13,8), %ymm5  # j = 12..15
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3
    addq    $8, %rax
    addq    $8, %r8
    cmpq    %r11, %rax
    jne     .Lkloop

    vmovupd %ymm0, (%rsi)
    vmovupd %ymm1, 32(%rsi)
    vmovupd %ymm2, 64(%rsi)
    vmovupd %ymm3, 96(%rsi)
    vpaddq  %ymm7, %ymm10, %ymm10   # next block: j += 16
    vpaddq  %ymm7, %ymm11, %ymm11
    vpaddq  %ymm7, %ymm12, %ymm12
    vpaddq  %ymm7, %ymm13, %ymm13
    addq    $128, %rsi
    subq    $1, %rdi
    jne     .Lblock

.Ltail:
    leaq    1(%r14), %rdx           # tail count = (i+1) & 15
    andq    $15, %rdx
    jz      .Lrowinc

    # --- tail sub-vector r = 0 : c0 = min(rdx,4) lanes ---
    movq    %rdx, %rcx
    cmpq    $4, %rcx
    jle     .Lts0
    movl    $4, %ecx
.Lts0:
    vmovq   %rcx, %xmm15
    vpbroadcastq %xmm15, %ymm15
    vpcmpgtq %ymm6, %ymm15, %ymm15  # qword mask: lanes 0..c-1 set
    vmaskmovpd (%rsi), %ymm15, %ymm0          # masked load (others -> 0)
    movq    %r13, %rax
    movq    %r9,  %r8
.Ltk0:
    vmovdqa %ymm15, %ymm4
    vgatherqpd %ymm4, (%rax,%ymm10,8), %ymm4
    vmulsd  (%r8), %xmm8, %xmm5
    vbroadcastsd %xmm5, %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    addq    $8, %rax
    addq    $8, %r8
    cmpq    %r11, %rax
    jne     .Ltk0
    vmaskmovpd %ymm0, %ymm15, (%rsi)          # masked store

    # --- tail sub-vector r = 1 : c1 = clamp(rdx-4, 0..4) ---
    cmpq    $4, %rdx
    jbe     .Lskip1
    movq    %rdx, %rcx
    subq    $4, %rcx
    cmpq    $4, %rcx
    jle     .Lts1
    movl    $4, %ecx
.Lts1:
    vmovq   %rcx, %xmm15
    vpbroadcastq %xmm15, %ymm15
    vpcmpgtq %ymm6, %ymm15, %ymm15
    vmaskmovpd 32(%rsi), %ymm15, %ymm1
    movq    %r13, %rax
    movq    %r9,  %r8
.Ltk1:
    vmovdqa %ymm15, %ymm4
    vgatherqpd %ymm4, (%rax,%ymm11,8), %ymm4
    vmulsd  (%r8), %xmm8, %xmm5
    vbroadcastsd %xmm5, %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1
    addq    $8, %rax
    addq    $8, %r8
    cmpq    %r11, %rax
    jne     .Ltk1
    vmaskmovpd %ymm1, %ymm15, 32(%rsi)
.Lskip1:

    # --- tail sub-vector r = 2 : c2 = clamp(rdx-8, 0..4) ---
    cmpq    $8, %rdx
    jbe     .Lskip2
    movq    %rdx, %rcx
    subq    $8, %rcx
    cmpq    $4, %rcx
    jle     .Lts2
    movl    $4, %ecx
.Lts2:
    vmovq   %rcx, %xmm15
    vpbroadcastq %xmm15, %ymm15
    vpcmpgtq %ymm6, %ymm15, %ymm15
    vmaskmovpd 64(%rsi), %ymm15, %ymm2
    movq    %r13, %rax
    movq    %r9,  %r8
.Ltk2:
    vmovdqa %ymm15, %ymm4
    vgatherqpd %ymm4, (%rax,%ymm12,8), %ymm4
    vmulsd  (%r8), %xmm8, %xmm5
    vbroadcastsd %xmm5, %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2
    addq    $8, %rax
    addq    $8, %r8
    cmpq    %r11, %rax
    jne     .Ltk2
    vmaskmovpd %ymm2, %ymm15, 64(%rsi)
.Lskip2:

    # --- tail sub-vector r = 3 : c3 = rdx-12 (1..3 when reached) ---
    cmpq    $12, %rdx
    jbe     .Lrowinc
    movq    %rdx, %rcx
    subq    $12, %rcx
    vmovq   %rcx, %xmm15
    vpbroadcastq %xmm15, %ymm15
    vpcmpgtq %ymm6, %ymm15, %ymm15
    vmaskmovpd 96(%rsi), %ymm15, %ymm3
    movq    %r13, %rax
    movq    %r9,  %r8
.Ltk3:
    vmovdqa %ymm15, %ymm4
    vgatherqpd %ymm4, (%rax,%ymm13,8), %ymm4
    vmulsd  (%r8), %xmm8, %xmm5
    vbroadcastsd %xmm5, %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    addq    $8, %rax
    addq    $8, %r8
    cmpq    %r11, %rax
    jne     .Ltk3
    vmaskmovpd %ymm3, %ymm15, 96(%rsi)

.Lrowinc:
    incq    %r14
    jmp     .Lrowloop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size syrk, .-syrk

    .section .rodata
    .p2align 5
.Lqv0123:
    .quad 0, 1, 2, 3

    .section .note.GNU-stack, "", @progbits
