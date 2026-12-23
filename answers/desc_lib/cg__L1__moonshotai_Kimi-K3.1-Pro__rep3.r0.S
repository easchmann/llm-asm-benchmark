    .text

# Subtract a contiguous source range from a contiguous destination range.
# Input:  rax = element count, rsi = source, rdi = destination
# Output: none; rax, rsi, rdi and xmm/ymm 0,1 are clobbered.
    .macro SUB_RANGE
.LSR_loop\@:
    cmpq    $4, %rax
    jb      .LSR_tail\@
    vmovupd (%rsi), %ymm0
    vmovupd (%rdi), %ymm1
    vsubpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rdi)
    addq    $32, %rsi
    addq    $32, %rdi
    subq    $4, %rax
    jmp     .LSR_loop\@
.LSR_tail\@:
    testq   %rax, %rax
    jz      .LSR_done\@
.LSR_scalar\@:
    vmovsd  (%rsi), %xmm0
    vmovsd  (%rdi), %xmm1
    vsubsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rdi)
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rax
    jnz     .LSR_scalar\@
.LSR_done\@:
    .endm

# Compute destination = A(source).
# Input: rsi = source, rdi = destination.
# Uses the grid dimensions and N saved by cg.  No calls are made.
    .macro APPLY_A
    movq    %rsi, %r10              # original source base
    movq    %rdi, %r11              # original destination base

    # destination = 6 * source
    vbroadcastsd .LC_six(%rip), %ymm4
    movq    %r12, %rax
.LAA_scale_loop\@:
    cmpq    $4, %rax
    jb      .LAA_scale_tail\@
    vmovupd (%rsi), %ymm0
    vmulpd  %ymm4, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi)
    addq    $32, %rsi
    addq    $32, %rdi
    subq    $4, %rax
    jmp     .LAA_scale_loop\@
.LAA_scale_tail\@:
    testq   %rax, %rax
    jz      .LAA_scale_done\@
.LAA_scale_scalar\@:
    vmovsd  (%rsi), %xmm0
    vmulsd  %xmm4, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi)
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rax
    jnz     .LAA_scale_scalar\@
.LAA_scale_done\@:

    # k neighbours, independently for each of the nx*ny rows.
    cmpq    $1, -48(%rbp)            # nz
    je      .LAA_after_k\@
    movq    -48(%rbp), %rcx          # nz
    movq    -80(%rbp), %rdx          # nx*ny rows
    movq    %r10, %r8
    movq    %r11, %r9
.LAA_k_row\@:
    # D[k] -= S[k+1], k = 0 .. nz-2
    leaq    8(%r8), %rsi
    movq    %r9, %rdi
    leaq    -1(%rcx), %rax
    SUB_RANGE

    # D[k+1] -= S[k], k = 0 .. nz-2
    movq    %r8, %rsi
    leaq    8(%r9), %rdi
    leaq    -1(%rcx), %rax
    SUB_RANGE

    movq    %rcx, %rax
    shlq    $3, %rax
    addq    %rax, %r8
    addq    %rax, %r9
    decq    %rdx
    jnz     .LAA_k_row\@
.LAA_after_k\@:

    # j neighbours.  Each direction is contiguous within one i-plane.
    cmpq    $1, -64(%rbp)            # ny
    je      .LAA_after_j\@
    movq    -56(%rbp), %rdx          # nx planes
    movq    -72(%rbp), %rcx          # plane = ny*nz
    movq    %r10, %r8
    movq    %r11, %r9
.LAA_j_plane\@:
    # For j=0..ny-2: D[j] -= S[j+1]
    movq    -48(%rbp), %rsi
    shlq    $3, %rsi
    addq    %r8, %rsi
    movq    %r9, %rdi
    movq    %rcx, %rax
    subq    -48(%rbp), %rax          # (ny-1)*nz elements
    SUB_RANGE

    # For j=1..ny-1: D[j] -= S[j-1]
    movq    %r8, %rsi
    movq    -48(%rbp), %rdi
    shlq    $3, %rdi
    addq    %r9, %rdi
    movq    %rcx, %rax
    subq    -48(%rbp), %rax
    SUB_RANGE

    movq    %rcx, %rax
    shlq    $3, %rax
    addq    %rax, %r8
    addq    %rax, %r9
    decq    %rdx
    jnz     .LAA_j_plane\@
.LAA_after_j\@:

    # i neighbours.  Both ranges are contiguous over complete planes.
    cmpq    $1, -56(%rbp)            # nx
    je      .LAA_done\@
    movq    -72(%rbp), %rcx          # plane

    # For i=0..nx-2: D[i] -= S[i+1]
    movq    %rcx, %rsi
    shlq    $3, %rsi
    addq    %r10, %rsi
    movq    %r11, %rdi
    movq    %r12, %rax
    subq    %rcx, %rax               # N-plane
    SUB_RANGE

    # For i=1..nx-1: D[i] -= S[i-1]
    movq    %r10, %rsi
    movq    %rcx, %rdi
    shlq    $3, %rdi
    addq    %r11, %rdi
    movq    %r12, %rax
    subq    %rcx, %rax
    SUB_RANGE
.LAA_done\@:
    .endm

    .globl  cg
    .type   cg, @function
    .p2align 4
cg:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $88, %rsp

    # Local stack slots, relative to rbp:
    #  -48  nz       -56  nx       -64  ny
    #  -72  ny*nz    -80  nx*ny    -88  remaining iterations
    #  -96  q        -104 rr       -112 alpha/beta
    movq    %rdx, -48(%rbp)
    movq    %rdi, -56(%rbp)
    movq    %rsi, -64(%rbp)
    movq    %rcx, -88(%rbp)

    movq    %r8, %r13               # b
    movq    %r9, %r14               # x
    movq    16(%rbp), %r15          # work; r = work

    movq    %rsi, %rax
    imulq   %rdx, %rax
    movq    %rax, -72(%rbp)         # plane = ny*nz

    movq    %rdi, %rcx
    imulq   %rsi, %rcx
    movq    %rcx, -80(%rbp)         # rows = nx*ny

    movq    %rcx, %r12
    imulq   %rdx, %r12              # N = nx*ny*nz

    movq    %r12, %rax
    shlq    $3, %rax                # N bytes
    leaq    (%r15,%rax), %rbx       # p = work + N
    leaq    (%rbx,%rax), %rcx       # q = work + 2*N
    movq    %rcx, -96(%rbp)

    # q = A(x)
    movq    %r14, %rsi
    movq    -96(%rbp), %rdi
    APPLY_A

    # r = b-q, p = r, and rr = r.r
    movq    %r12, %rax
    movq    %r13, %rsi
    movq    -96(%rbp), %rdi
    movq    %r15, %r8
    movq    %rbx, %r9
    vxorpd  %ymm2, %ymm2, %ymm2
.Lcg_initial_loop:
    cmpq    $4, %rax
    jb      .Lcg_initial_tail
    vmovupd (%rsi), %ymm0
    vsubpd  (%rdi), %ymm0, %ymm0
    vmovupd %ymm0, (%r8)
    vmovupd %ymm0, (%r9)
    vmulpd  %ymm0, %ymm0, %ymm1
    vaddpd  %ymm1, %ymm2, %ymm2
    addq    $32, %rsi
    addq    $32, %rdi
    addq    $32, %r8
    addq    $32, %r9
    subq    $4, %rax
    jmp     .Lcg_initial_loop
.Lcg_initial_tail:
    vextractf128 $1, %ymm2, %xmm1
    vaddpd  %xmm1, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    testq   %rax, %rax
    jz      .Lcg_initial_done
.Lcg_initial_scalar:
    vmovsd  (%rsi), %xmm0
    vsubsd  (%rdi), %xmm0, %xmm0
    vmovsd  %xmm0, (%r8)
    vmovsd  %xmm0, (%r9)
    vmulsd  %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm2, %xmm2
    addq    $8, %rsi
    addq    $8, %rdi
    addq    $8, %r8
    addq    $8, %r9
    decq    %rax
    jnz     .Lcg_initial_scalar
.Lcg_initial_done:
    vmovsd  %xmm2, -104(%rbp)

    cmpq    $0, -88(%rbp)
    je      .Lcg_finish

    .p2align 4
.Lcg_iteration:
    # q = A(p)
    movq    %rbx, %rsi
    movq    -96(%rbp), %rdi
    APPLY_A

    # Compute p.q
    movq    %r12, %rax
    movq    %rbx, %rsi
    movq    -96(%rbp), %rdi
    vxorpd  %ymm2, %ymm2, %ymm2
.Lcg_pq_loop:
    cmpq    $4, %rax
    jb      .Lcg_pq_tail
    vmovupd (%rsi), %ymm0
    vmulpd  (%rdi), %ymm0, %ymm0
    vaddpd  %ymm0, %ymm2, %ymm2
    addq    $32, %rsi
    addq    $32, %rdi
    subq    $4, %rax
    jmp     .Lcg_pq_loop
.Lcg_pq_tail:
    vextractf128 $1, %ymm2, %xmm1
    vaddpd  %xmm1, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    testq   %rax, %rax
    jz      .Lcg_pq_done
.Lcg_pq_scalar:
    vmovsd  (%rsi), %xmm0
    vmulsd  (%rdi), %xmm0, %xmm0
    vaddsd  %xmm0, %xmm2, %xmm2
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rax
    jnz     .Lcg_pq_scalar
.Lcg_pq_done:

    # alpha = rr / (p.q)
    vmovsd  -104(%rbp), %xmm0
    vdivsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, -112(%rbp)

    # x += alpha*p, r -= alpha*q, and form rr_new = r.r
    vbroadcastsd -112(%rbp), %ymm3
    movq    %r12, %rax
    movq    %r14, %rsi              # x
    movq    %rbx, %rdi              # p
    movq    -96(%rbp), %r8          # q
    movq    %r15, %r9               # r
    vxorpd  %ymm2, %ymm2, %ymm2
.Lcg_update_loop:
    cmpq    $4, %rax
    jb      .Lcg_update_tail

    vmovupd (%rsi), %ymm0
    vmovupd (%rdi), %ymm1
    vmulpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rsi)

    vmovupd (%r8), %ymm1
    vmulpd  %ymm3, %ymm1, %ymm1
    vmovupd (%r9), %ymm0
    vsubpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r9)

    vmulpd  %ymm0, %ymm0, %ymm1
    vaddpd  %ymm1, %ymm2, %ymm2

    addq    $32, %rsi
    addq    $32, %rdi
    addq    $32, %r8
    addq    $32, %r9
    subq    $4, %rax
    jmp     .Lcg_update_loop
.Lcg_update_tail:
    vextractf128 $1, %ymm2, %xmm1
    vaddpd  %xmm1, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    testq   %rax, %rax
    jz      .Lcg_update_done
.Lcg_update_scalar:
    vmovsd  (%rsi), %xmm0
    vmovsd  (%rdi), %xmm1
    vmulsd  %xmm3, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi)

    vmovsd  (%r8), %xmm1
    vmulsd  %xmm3, %xmm1, %xmm1
    vmovsd  (%r9), %xmm0
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r9)

    vmulsd  %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm2, %xmm2

    addq    $8, %rsi
    addq    $8, %rdi
    addq    $8, %r8
    addq    $8, %r9
    decq    %rax
    jnz     .Lcg_update_scalar
.Lcg_update_done:

    # beta = rr_new/rr; save rr_new for the next iteration and return.
    vdivsd  -104(%rbp), %xmm2, %xmm1
    vmovsd  %xmm2, -104(%rbp)
    vmovsd  %xmm1, -112(%rbp)

    # p = r + beta*p
    vbroadcastsd -112(%rbp), %ymm3
    movq    %r12, %rax
    movq    %r15, %rsi              # r
    movq    %rbx, %rdi              # p
.Lcg_p_update_loop:
    cmpq    $4, %rax
    jb      .Lcg_p_update_tail
    vmovupd (%rdi), %ymm0
    vmulpd  %ymm3, %ymm0, %ymm0
    vaddpd  (%rsi), %ymm0, %ymm0
    vmovupd %ymm0, (%rdi)
    addq    $32, %rsi
    addq    $32, %rdi
    subq    $4, %rax
    jmp     .Lcg_p_update_loop
.Lcg_p_update_tail:
    testq   %rax, %rax
    jz      .Lcg_p_update_done
.Lcg_p_update_scalar:
    vmovsd  (%rdi), %xmm0
    vmulsd  %xmm3, %xmm0, %xmm0
    vaddsd  (%rsi), %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi)
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rax
    jnz     .Lcg_p_update_scalar
.Lcg_p_update_done:

    decq    -88(%rbp)
    jnz     .Lcg_iteration

.Lcg_finish:
    vmovsd  -104(%rbp), %xmm0
    vzeroupper
    addq    $88, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size   cg, .-cg

    .section .rodata
    .p2align 3
.LC_six:
    .double 6.0

    .section .note.GNU-stack,"",@progbits
