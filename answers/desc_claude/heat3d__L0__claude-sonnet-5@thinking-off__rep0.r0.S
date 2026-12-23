# void heat3d(long tsteps, long n, double *A, double *B)
# System V AMD64 ABI: rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Computes, for each timestep, a 7-point stencil update from A into B,
# then the same stencil update from B into A, for interior points
# 1 <= i,j,k <= n-2. Boundary elements are left untouched.

.globl heat3d
.text

.p2align 4
heat3d:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    movq    %rdi, %r15        # tsteps
    movq    %rsi, %r14        # n
    movq    %rdx, %r12        # A
    movq    %rcx, %r13        # B

    cmpq    $1, %r15
    jl      .Lheat3d_done

    movq    %r14, %rbx
    subq    $2, %rbx          # rbx = n-2 (max interior index)
    cmpq    $1, %rbx
    jl      .Lheat3d_done     # no interior points: nothing to do

    movq    %r15, %rbp        # tsteps counter

.Lheat3d_timestep_loop:
    # Pass 1: src = A, dst = B
    movq    %r12, %rdi
    movq    %r13, %rsi
    movq    %r14, %rdx
    movq    %rbx, %rcx
    call    heat3d_stencil_pass

    # Pass 2: src = B, dst = A
    movq    %r13, %rdi
    movq    %r12, %rsi
    movq    %r14, %rdx
    movq    %rbx, %rcx
    call    heat3d_stencil_pass

    decq    %rbp
    jnz     .Lheat3d_timestep_loop

.Lheat3d_done:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

# ------------------------------------------------------------------
# heat3d_stencil_pass(double *src, double *dst, long n, long nm2)
#   rdi = src, rsi = dst, rdx = n, rcx = n-2 (max interior index)
#   Performs one full stencil sweep over interior points i,j,k in [1, n-2].
#   Local function; preserves all callee-saved registers it uses.
# ------------------------------------------------------------------
.p2align 4
heat3d_stencil_pass:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    movq    %rdi, %r8         # src
    movq    %rsi, %r9         # dst
    movq    %rdx, %rbp        # n
    movq    %rcx, %r11        # n-2 (max index)

    movq    %rbp, %r15
    imulq   %rbp, %r15        # r15 = n*n  (i-stride in elements)

    movq    $1, %rcx          # i = 1
.Lssp_i_loop:
    cmpq    %r11, %rcx
    jg      .Lssp_i_loop_end

    movq    $1, %rdx          # j = 1
.Lssp_j_loop:
    cmpq    %r11, %rdx
    jg      .Lssp_j_loop_end

    # base = (i*n + j)*n   (linear index for k=0 at this i,j)
    movq    %rcx, %rax
    imulq   %rbp, %rax        # i*n
    addq    %rdx, %rax        # i*n + j
    imulq   %rbp, %rax        # (i*n+j)*n

    leaq    (%r8,%rax,8), %r12    # &AT(src,i,j,0)
    leaq    (%r9,%rax,8), %r13    # &AT(dst,i,j,0)

    movq    $1, %rsi              # k = 1
.Lssp_k_loop:
    cmpq    %r11, %rsi
    jg      .Lssp_k_loop_end

    leaq    (%r12,%rsi,8), %rax   # &AT(src,i,j,k)  (center pointer)

    movq    %r15, %r10
    leaq    (%rax,%r10,8), %r14   # &AT(src,i+1,j,k)
    negq    %r10
    leaq    (%rax,%r10,8), %rbx   # &AT(src,i-1,j,k)

    movsd   (%rax), %xmm1         # center
    movsd   (%r14), %xmm2         # i+1
    movsd   (%rbx), %xmm3         # i-1

    movq    %rbp, %r10
    leaq    (%rax,%r10,8), %r14   # &AT(src,i,j+1,k)
    negq    %r10
    leaq    (%rax,%r10,8), %rbx   # &AT(src,i,j-1,k)

    movsd   (%r14), %xmm4         # j+1
    movsd   (%rbx), %xmm5         # j-1

    movsd   8(%rax), %xmm6        # k+1
    movsd   -8(%rax), %xmm7       # k-1

    movapd  %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0
    addsd   %xmm5, %xmm0
    addsd   %xmm6, %xmm0
    addsd   %xmm7, %xmm0          # sum of 6 neighbors

    movsd   .Lheat3d_six(%rip), %xmm8
    mulsd   %xmm1, %xmm8          # 6 * center
    subsd   %xmm8, %xmm0          # neighbors_sum - 6*center

    movsd   .Lheat3d_eighth(%rip), %xmm9
    mulsd   %xmm9, %xmm0          # * 0.125
    addsd   %xmm1, %xmm0          # + center

    movsd   %xmm0, (%r13,%rsi,8)

    incq    %rsi
    jmp     .Lssp_k_loop

.Lssp_k_loop_end:
    incq    %rdx
    jmp     .Lssp_j_loop

.Lssp_j_loop_end:
    incq    %rcx
    jmp     .Lssp_i_loop

.Lssp_i_loop_end:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

.section .rodata
.p2align 3
.Lheat3d_eighth:
    .double 0.125
.Lheat3d_six:
    .double 6.0
