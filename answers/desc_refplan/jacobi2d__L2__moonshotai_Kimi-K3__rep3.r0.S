# void jacobi2d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# A full step is B <- stencil(A) followed by A <- stencil(B), so the whole
# computation is 2*tsteps identical half-steps with source/destination
# swapped after each one.
#
# Register use:
#   rdi    half-step counter (= 2*tsteps), decremented to zero
#   rsi    n (unchanged)
#   rdx    current source base, rcx current destination base (xchg each half-step)
#   r13    row stride in bytes (8*n)
#   r14    n-1 (exclusive bound for interior i and j)
#   rax    end of vector loop: 1 + ((n-2) & -4)
#   rbx    source row i-1, r10 source row i, r12 source row i+1
#   r11    destination row i
#   r8     row index i, r9 column index j
#   ymm15  0.2 broadcast, ymm0/xmm0 accumulator

    .text
    .globl  jacobi2d
    .type   jacobi2d, @function
jacobi2d:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    addq    %rdi, %rdi              # 2*tsteps half-steps
    leaq    (,%rsi,8), %r13         # row stride = 8*n bytes
    leaq    -1(%rsi), %r14          # n-1

    leaq    -2(%rsi), %rax          # vector end = 1 + ((n-2) & -4)
    andq    $-4, %rax
    addq    $1, %rax

    vbroadcastsd .LC0(%rip), %ymm15 # 0.2 in all lanes

.Lhalfstep:
    # row pointers for row i = 1
    movq    %rdx, %rbx              # source row 0
    leaq    (%rdx,%r13), %r10       # source row 1
    leaq    (%r10,%r13), %r12       # source row 2
    leaq    (%rcx,%r13), %r11       # destination row 1
    movl    $1, %r8d                # i = 1

.Lrowloop:
    movl    $1, %r9d                # j = 1

    # vector part: 4 doubles at a time while j < rax
.Lvecloop:
    cmpq    %rax, %r9
    jge     .Lvecdone
    vmovupd (%r10,%r9,8), %ymm0     # centre
    vaddpd  -8(%r10,%r9,8), %ymm0, %ymm0    # left
    vaddpd  8(%r10,%r9,8), %ymm0, %ymm0     # right
    vaddpd  (%r12,%r9,8), %ymm0, %ymm0      # row i+1
    vaddpd  (%rbx,%r9,8), %ymm0, %ymm0      # row i-1
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%r9,8)
    addq    $4, %r9
    jmp     .Lvecloop
.Lvecdone:

    # scalar part: remaining elements while j < n-1
.Lscalarloop:
    cmpq    %r14, %r9
    jge     .Lscalardone
    vmovsd  (%r10,%r9,8), %xmm0     # centre
    vaddsd  -8(%r10,%r9,8), %xmm0, %xmm0    # left
    vaddsd  8(%r10,%r9,8), %xmm0, %xmm0     # right
    vaddsd  (%r12,%r9,8), %xmm0, %xmm0      # row i+1
    vaddsd  (%rbx,%r9,8), %xmm0, %xmm0      # row i-1
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11,%r9,8)
    addq    $1, %r9
    jmp     .Lscalarloop
.Lscalardone:

    # advance to next row
    addq    %r13, %rbx
    addq    %r13, %r10
    addq    %r13, %r11
    addq    %r13, %r12
    addq    $1, %r8
    cmpq    %r14, %r8               # i < n-1 ?
    jl      .Lrowloop

    xchgq   %rdx, %rcx              # swap source and destination
    subq    $1, %rdi
    jne     .Lhalfstep

    vzeroupper
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size   jacobi2d, .-jacobi2d

    .section .rodata.cst8,"aM",@progbits,8
    .align 8
.LC0:
    .double 0.2
