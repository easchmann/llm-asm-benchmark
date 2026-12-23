# jacobi2d - 2D Jacobi stencil, x86-64, AVX, GNU as (AT&T syntax)
#
# void jacobi2d(long tsteps, long n, double *A, double *B)
#   %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B
#
# Each timestep = two stencil sweeps:
#   pass 1: B <- 0.2 * stencil(A),  pass 2: A <- 0.2 * stencil(B)
# Implemented as one sweep body with src/dst bases (%r14/%r15) exchanged
# between passes. Interior points only (1 <= i,j <= n-2); borders untouched.

    .text
    .globl  jacobi2d
    .type   jacobi2d, @function
jacobi2d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %rbx                  # %rbx = timestep countdown
    movq    %rsi, %rbp
    subq    $2, %rbp                    # %rbp = n - 2 (interior extent)
    leaq    (,%rsi,8), %r13             # %r13 = 8*n   (row stride, bytes)
    subq    $4, %rsi                    # %rsi = n - 4 (exclusive vector j bound)

    vbroadcastsd .LC0(%rip), %ymm8      # ymm8 = {0.2, 0.2, 0.2, 0.2} (stays live)

# ---------------- outer loop: timesteps ----------------
.Louter:
    testq   %rbx, %rbx
    jle     .Ldone
    movq    %rdx, %r14                  # src base = A
    movq    %rcx, %r15                  # dst base = B
    movl    $2, %r12d                   # two passes per timestep

# ---------------- pass loop ----------------
.Lpass:
    movq    %rbp, %rdi                  # rows remaining = n - 2
    leaq    (%r14,%r13), %r8            # %r8  = &src[1][0]
    leaq    (%r15,%r13), %r9            # %r9  = &dst[1][0]
    testq   %rdi, %rdi
    jle     .Lpass_end

# ---------------- row loop: i = 1 .. n-2 ----------------
.Lrow:
    movq    %r8, %r10
    subq    %r13, %r10                  # %r10 = &src[i-1][0] (up)
    leaq    (%r8,%r13), %r11            # %r11 = &src[i+1][0] (down)
    movl    $1, %eax                    # j = 1

    cmpq    %rsi, %rax                  # vector body while j < n-4 (j+3 <= n-2)
    jge     .Lscal_check
# --- vector column loop: 4 doubles per iteration ---
.Lvec:
    vmovupd (%r8,%rax,8), %ymm0         # center
    vaddpd  -8(%r8,%rax,8), %ymm0, %ymm0   # + left
    vaddpd   8(%r8,%rax,8), %ymm0, %ymm0   # + right
    vaddpd  (%r11,%rax,8), %ymm0, %ymm0    # + down (i+1)
    vaddpd  (%r10,%rax,8), %ymm0, %ymm0    # + up   (i-1)
    vmulpd  %ymm8, %ymm0, %ymm0         # * 0.2
    vmovupd %ymm0, (%r9,%rax,8)         # dst[i][j..j+3]
    addq    $4, %rax
    cmpq    %rsi, %rax
    jl      .Lvec

.Lscal_check:
    cmpq    %rbp, %rax                  # scalar body while j <= n-2
    jg      .Lrow_next
# --- scalar column loop: tail / small n ---
.Lscal:
    vmovsd  (%r8,%rax,8), %xmm0         # center
    vaddsd  -8(%r8,%rax,8), %xmm0, %xmm0   # + left
    vaddsd   8(%r8,%rax,8), %xmm0, %xmm0   # + right
    vaddsd  (%r11,%rax,8), %xmm0, %xmm0    # + down (i+1)
    vaddsd  (%r10,%rax,8), %xmm0, %xmm0    # + up   (i-1)
    vmulsd  %xmm8, %xmm0, %xmm0         # * 0.2
    vmovsd  %xmm0, (%r9,%rax,8)         # dst[i][j]
    incq    %rax
    cmpq    %rbp, %rax
    jle     .Lscal

.Lrow_next:
    addq    %r13, %r8                   # advance to next row
    addq    %r13, %r9
    decq    %rdi
    jnz     .Lrow

.Lpass_end:
    xchgq   %r14, %r15                  # swap src/dst: pass 2 reads B, writes A
    decq    %r12
    jnz     .Lpass

    decq    %rbx
    jmp     .Louter

# ---------------- epilogue ----------------
.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size   jacobi2d, .-jacobi2d

    .section .rodata
    .align 8
.LC0:
    .double 0.2

    .section .note.GNU-stack,"",@progbits
