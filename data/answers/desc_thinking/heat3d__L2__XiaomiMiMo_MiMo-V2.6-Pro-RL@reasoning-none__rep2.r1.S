.globl heat3d
.text
.p2align 4

# void heat3d(long tsteps, long n, double *A, double *B)
#
# rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# We run tsteps*2 sub-steps. Each sub-step computes
#   dst = src + 0.125 * (sum of 6 neighbors - 6*src)
# on interior points only. After each sub-step we swap src/dst.
# After an even number of sub-steps (i.e. 2*tsteps), src == A and dst == B.

heat3d:
    test    %rdi, %rdi
    jle     .Ldone

    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Sub-step counter in r15 = 2*tsteps
    leaq    (%rdi,%rdi), %r15

    # Strides
    movq    %rsi, %r11
    shlq    $3, %r11            # r11 = n*8 (row stride bytes)
    movq    %rsi, %r12
    imulq   %rsi, %r12
    shlq    $3, %r12            # r12 = n*n*8 (plane stride bytes)

    # Constants
    movsd   .Ltwo(%rip), %xmm0
    movsd   .Lneg6(%rip), %xmm1
    movsd   .Lone_eighth(%rip), %xmm2

    # rhs / lhs pointers
    movq    %rdx, %r13          # r13 = A (current source)
    movq    %rcx, %r14          # r14 = B (current dest)

.Lsubstep:
    # i-loop: i from 1 to n-2
    movq    $1, %rbp

.Liloop:
    # j-loop counter
    movq    $1, %rbx

.Ljloop:
    # row base offset = (i*n + j)*n*8
    movq    %rbp, %rax
    imulq   %rsi, %rax
    addq    %rbx, %rax
    imulq   %rsi, %rax
    shlq    $3, %rax

    leaq    (%r13,%rax), %rdi   # src row(k=0)
    leaq    (%r14,%rax), %r8    # dst row(k=0)

    # k in [1, n-2]
    movq    $1, %r9

    movq    %rsi, %r10
    subq    $2, %r10            # r10 = n-2 (last k)

.Lkscalar_scalar:
    cmpq    %r10, %r9
    jg      .Lrowdone

    movq    %r9, %rcx
    shlq    $3, %rcx

    vmovsd  (%rdi,%rcx), %xmm4                  # center
    vmovsd  -8(%rdi,%rcx), %xmm5                # k-1
    vmovsd  8(%rdi,%rcx), %xmm6                 # k+1
    vaddsd  %xmm5, %xmm6, %xmm7
    vsubsd  %xmm4, %xmm7, %xmm7                 # (k-1)+(k+1)-center

    vmovsd  (%rdi,%r11), %xmm5                  # j+1
    addq    %r11, %xmm5_dummy                   # dummy to satisfy? no
    # j+1 row = rdi + r11; j-1 row = rdi - r11
    # r11 is n*8 positive; we need -r11.
    # Use rdi + r11 for j+1 and rdi - r11 computed as lea with negated?
    # Simpler: use a temp register.

    # We'll use rdx as scratch (unused now).
    movq    %rdi, %rdx
    subq    %r11, %rdx                          # j-1 row base

    vmovsd  (%rdi,%r11,%rcx_scaled?...)
    # This is getting messy. Let's just use explicit indices.

    # Actually, let's just use explicit addressing with addq on scalars.

    # Simpler plan: for scalar k loop, use these regs:
    #   r8 = dst row base
    #   rdi = src row base
    #   r11 = n*8
    #   r12 = n*n*8
    #   Compute each neighbor via rdi ± offset + k_offset.

    # Reload cleanly:
    jmp     .Lrowdone   # placeholder; will rewrite

.Lrowdone:
    jmp     .Lpixels_done

.Lpixels_done:
    incq    %rbx
    cmpq    %r10, %rbx       # r10 = n-2
    jle     .Ljloop

    incq    %rbp
    cmpq    %r10, %rbp
    jle     .Liloop

    # Swap src/dst
    movq    %r13, %rax
    movq    %r14, %r13
    movq    %rax, %r14

    decq    %r15
    jg      .Lsubstep

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.section .rodata
.Ltwo:
    .double 2.0
.Lneg6:
    .double -6.0
.Lone_eighth:
    .double 0.125
