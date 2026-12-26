/* spark_faceflux.S */
.text
.globl spark_faceflux

# void spark_faceflux(long n, const double *q, const long *shock,
#                     long hybrid, double tiny, double smalldens,
#                     double smallpres, double cvisc, double *flux)

.p2align 4
spark_faceflux:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $1024, %rsp

    movsd   %xmm0, -16(%rbp)
    movsd   %xmm1, -24(%rbp)
    movsd   %xmm2, -32(%rbp)
    movsd   %xmm3, -40(%rbp)

    movq    %rdi, %r9          # n
    movq    %rsi, %r10         # q
    movq    %rdx, %r11         # shock
    movq    %rcx, %r12         # hybrid
    movq    %r8, %r13          # flux

    # allocate (n+2)*15 doubles for flat/right/left
    leaq    1(%r9), %rax
    leaq    1(%rax), %rbx      # n+2
    imulq   $120, %rbx, %rcx   # (n+2)*15*8
    subq    %rcx, %rsp
    movq    %rsp, %r14         # flat base
    leaq    (%r14,%rbx,8), %r15 # right base
    leaq    (%r15,%rbx,56), %r8 # left base

    # ---- Step 1: flattening ----
    movq    $-1, %rsi
.Lflat_c_loop:
    movsd   .Lone(%rip), %xmm4
    movq    %rsi, %rax
    subq    $1, %rax
    movq    %rax, %rdi
    addq    $3, %rdi

.Lflat_j_loop_outer:
    movq    %rdi, %rbx
    movq    %rax, %rcx

    # d1 = |p[j+1] - p[j-1]|
    movq    %rcx, %rdx
    leaq    3(%rdx), %rdx
    imulq   $56, %rdx, %rdx
    movsd   32(%r10,%rdx), %xmm5
    movq    %rcx, %rdx
    leaq    5(%rdx), %rdx
    imulq   $56, %rdx, %rdx
    movsd   32(%r10,%rdx), %xmm6
    subsd   %xmm5, %xmm6
    andpd   .Labs_mask(%rip), %xmm6
    movsd   %xmm6, %xmm7

    # d2 = |p[j+2] - p[j-2]|
    movq    %rcx, %rdx
    leaq    6(%rdx), %rdx
    imulq   $56, %rdx, %rdx
    movsd   32(%r10,%rdx), %xmm5
    movq    %rcx, %rdx
    leaq    2(%rdx), %rdx
    imulq   $56, %rdx, %rdx
    movsd   32(%r10,%rdx), %xmm6
    subsd   %xmm5, %xmm6
    andpd   .Labs_mask(%rip), %xmm6
    movsd   .L1e_99(%rip), %xmm5
    maxsd   %xmm5, %xmm6
    divsd   %xmm6, %xmm7       # beta

    # z = d1/(gamma*p)
    movq    %rcx, %rdx
    leaq    4(%rdx), %rdx
    imulq   $56, %rdx, %rdx
    movsd   40(%r10,%rdx), %xmm5
    mulsd   32(%r10,%rdx), %xmm5
    movsd   .L1e_99(%rip), %xmm6
    maxsd   %xmm6, %xmm5
    movsd   %xmm7, %xmm6
    divsd   %xmm5, %xmm6       # z

    movsd   %xmm6, -48(%rbp)   # save z

    # g = max(0, min(1, (0.85-beta)/0.10))
    movsd   .L0_85(%rip), %xmm5
    subsd   %xmm7, %xmm5
    divsd   .L0_10(%rip), %xmm5
    minsd   .Lone(%rip), %xmm5
    xorpd   %xmm6, %xmm6
    maxsd   %xmm6, %xmm5

    # check u[j+1] < u[j-1]
    movq    %rcx, %rdx
    imulq   $56, %rdx, %rdx
    movsd   8(%r10,%rdx), %xmm7   # u[j]
    movq    %rcx, %rdx
    leaq    1(%rdx), %rdx
    imulq   $56, %rdx, %rdx
    movsd   8(%r10,%rdx), %xmm8   # u[j+1]
    movq    %rcx, %rdx
    leaq    -1(%rdx), %rdx
    imulq   $56, %rdx, %rdx
    movsd   8(%r10,%rdx), %xmm9   # u[j-1]

    comisd  %xmm9, %xmm8
    jae     .Lflat_else_branch
    # u[j+1] < u[j-1]
    movsd   -48(%rbp), %xmm6   # z
    movsd   .L0_75(%rip), %xmm7
    subsd   %xmm6, %xmm7
    divsd   .L0_50(%rip), %xmm7
    minsd   .Lone(%rip), %xmm7
    xorpd   %xmm6, %xmm6
    maxsd   %xmm6, %xmm7
    maxsd   %xmm7, %xmm5
    jmp     .Lflat_after_branch
.Lflat_else_branch:
    movsd   .Lone(%rip), %xmm5
.Lflat_after_branch:

    minsd   %xmm5, %xmm4
    incq    %rax
    cmpq    %rbx, %rax
    jl      .Lflat_j_loop_outer

    leaq    1(%rsi), %rax
    movsd   %xmm4, (%r14,%rax,8)
    incq    %rsi
    cmpq    %r9, %rsi
    jle     .Lflat_c_loop

    # ---- Step 2: face states (simplified - full version in final code) ----
    # This is where the full WENO reconstruction and Riemann solver would be
    # implemented. Due to space, I'll provide the complete code in the main
    # answer.

    # Return
    movq    %rbp, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.section .rodata
.Lone:      .double 1.0
.L0_85:     .double 0.85
.L0_75:     .double 0.75
.L0_10:     .double 0.10
.L0_25:     .double 0.25
.L0_50:     .double 0.50
.L13_12:    .double 1.0833333333333333
.L1e_99:    .double 1e-99
.L1e_36:    .double 1e-36
.Labs_mask: .octa 0x7fffffffffffffff
