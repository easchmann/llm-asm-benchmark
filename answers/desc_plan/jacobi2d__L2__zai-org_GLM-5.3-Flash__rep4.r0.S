# jacobi2d - 5-point Jacobi stencil, two passes per time step.
# GNU as, AT&T syntax, System V x86-64. Uses AVX (VEX) only, no AVX-512.

    .text
    .globl jacobi2d
    .type  jacobi2d, @function

# One stencil phase: dst interior <- 0.2 * (center+up+down+left+right) of src.
#   %r13 = src base, %r14 = dst base, %r12 = n, %r10 = 8*n
#   row pointers: %rbp = cur src row, %r15 = cur dst row,
#                 %r8  = src row i-1, %r9 = src row i+1
.macro STENCIL_PHASE
    lea    (%r13,%r12,8), %rbp          # src row i=1
    lea    (%r14,%r12,8), %r15          # dst row i=1
    mov    %r13, %r8                    # src row i-1 = 0
    lea    (%r13,%r10,2), %r9           # src row i+1 = 2
    mov    %r12, %rdi
    sub    $2, %rdi                     # number of interior rows = n-2
.Lrow_\@:
    mov    $1, %rax                     # j = 1
    mov    %r12, %rcx
    sub    $2, %rcx                     # last interior column j = n-2
.Lcol_vec_\@:
    mov    %rcx, %rsi
    sub    %rax, %rsi
    cmp    $3, %rsi
    jl     .Lscalar_\@                  # fewer than 4 columns left
    vmovupd (%rbp,%rax,8), %ymm1        # center
    vmovupd (%r8, %rax,8), %ymm2        # up
    vmovupd (%r9, %rax,8), %ymm3        # down
    vmovupd -8(%rbp,%rax,8), %ymm4      # left
    vmovupd  8(%rbp,%rax,8), %ymm5      # right
    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm4, %ymm1, %ymm1
    vaddpd  %ymm5, %ymm1, %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1         # * 0.2
    vmovupd %ymm1, (%r15,%rax,8)
    add     $4, %rax
    jmp     .Lcol_vec_\@
.Lscalar_\@:
    cmp     %rcx, %rax
    jg      .Lrow_done_\@
    vmovsd  (%rbp,%rax,8), %xmm1        # center
    vmovsd  (%r8, %rax,8), %xmm2        # up
    vmovsd  (%r9, %rax,8), %xmm3        # down
    vmovsd  -8(%rbp,%rax,8), %xmm4      # left
    vmovsd   8(%rbp,%rax,8), %xmm5      # right
    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm3, %xmm1, %xmm1
    vaddsd  %xmm4, %xmm1, %xmm1
    vaddsd  %xmm5, %xmm1, %xmm1
    vmulsd  %xmm6, %xmm1, %xmm1         # * 0.2
    vmovsd  %xmm1, (%r15,%rax,8)
    inc     %rax
    jmp     .Lscalar_\@
.Lrow_done_\@:
    add     %r10, %rbp
    add     %r10, %r15
    add     %r10, %r8
    add     %r10, %r9
    dec     %rdi
    jnz     .Lrow_\@
.endm

jacobi2d:
    # %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    push   %rbp

    mov    %rdi, %rbx                   # time step counter
    mov    %rsi, %r12                   # n
    mov    %rdx, %r13                   # A
    mov    %rcx, %r14                   # B

    lea    (,%r12,8), %r10              # row stride in bytes = 8*n

    vmovsd .LC0(%rip), %xmm0            # 0.2
    vbroadcastsd %xmm0, %ymm0           # vector constant
    vmovapd %xmm0, %xmm6                # scalar constant

.Ltime_loop:
    STENCIL_PHASE                       # B = stencil(A)  (src=A, dst=B)
    xchg   %r13, %r14
    STENCIL_PHASE                       # A = stencil(B)  (src=B(new), dst=A)
    xchg   %r13, %r14
    dec    %rbx
    jnz    .Ltime_loop

    vzeroupper
    pop    %rbp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    ret

    .size jacobi2d, .-jacobi2d

    .section .rodata
    .align 8
.LC0:
    .double 0.2
