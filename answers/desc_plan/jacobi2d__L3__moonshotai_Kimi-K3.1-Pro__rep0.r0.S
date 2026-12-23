    .section .rodata
    .align 8
.LC_point_two:
    .double 0.2

    .text
    .globl jacobi2d
    .type jacobi2d, @function

# Process all interior rows from the source row base in RDX to the
# destination row base in RCX. RAX contains the number of interior rows.
.macro JACOBI_SWEEP
.Lsweep_row\@:
    leaq    8(%rdx), %r8              # source element (i, 1)
    leaq    8(%rcx), %r9              # destination element (i, 1)

    movq    %rbp, %rsi
    andq    $-4, %rsi                 # 4 * floor(m / 4)
    leaq    (%r8,%rsi,8), %r10        # end of vectorized portion
    leaq    (%r8,%rbp,8), %r11        # end of all interior elements

    cmpq    %r10, %r8
    je      .Lsweep_scalar_check\@

.Lsweep_vector\@:
    vmovupd (%r8), %ymm0              # center
    vmovupd -8(%r8), %ymm1            # left
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd 8(%r8), %ymm1             # right
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd (%r8,%rbx), %ymm1         # down
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd (%r8,%r13), %ymm1         # up
    vaddpd  %ymm1, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r9)

    addq    $32, %r8
    addq    $32, %r9
    cmpq    %r10, %r8
    jne     .Lsweep_vector\@

.Lsweep_scalar_check\@:
    cmpq    %r11, %r8
    je      .Lsweep_row_done\@

.Lsweep_scalar\@:
    vmovsd  (%r8), %xmm0              # center
    vmovsd  -8(%r8), %xmm1            # left
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  8(%r8), %xmm1             # right
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  (%r8,%rbx), %xmm1         # down
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  (%r8,%r13), %xmm1         # up
    vaddsd  %xmm1, %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%r9)

    addq    $8, %r8
    addq    $8, %r9
    cmpq    %r11, %r8
    jne     .Lsweep_scalar\@

.Lsweep_row_done\@:
    addq    %rbx, %rdx
    addq    %rbx, %rcx
    decq    %rax
    jne     .Lsweep_row\@
.endm

jacobi2d:
    # Harmless early return for invalid or empty inputs.
    cmpq    $3, %rsi
    jl      .Lreturn_early
    testq   %rdi, %rdi
    jle     .Lreturn_early

    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12                # remaining time steps
    leaq    -2(%rsi), %rbp            # m = n - 2
    leaq    (,%rsi,8), %rbx           # S = 8 * n
    movq    %rbx, %r13
    negq    %r13                      # -S
    movq    %rdx, %r14                # original A
    movq    %rcx, %r15                # original B

    vbroadcastsd .LC_point_two(%rip), %ymm15

.Ltime_loop:
    # First sweep: A -> B, starting at row 1.
    leaq    (%r14,%rbx), %rdx
    leaq    (%r15,%rbx), %rcx
    movq    %rbp, %rax
    JACOBI_SWEEP

    # Second sweep: B -> A, starting at row 1.
    leaq    (%r15,%rbx), %rdx
    leaq    (%r14,%rbx), %rcx
    movq    %rbp, %rax
    JACOBI_SWEEP

    decq    %r12
    jne     .Ltime_loop

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.Lreturn_early:
    ret

    .size jacobi2d, .-jacobi2d
    .section .note.GNU-stack,"",@progbits
