    .text
    .globl jacobi2d
    .type jacobi2d, @function

jacobi2d:
    pushq   %rbx
    pushq   %r12

    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    # Convert tsteps to 2*tsteps half-steps
    movq    %rdi, %r12
    salq    $1, %r12          # r12 = 2 * tsteps (half-step counter)

    # r13 = 8 * n (row stride in bytes)
    movq    %rsi, %rbx
    salq    $3, %rbx          # rbx = 8 * n

    # r14 = n - 1 (loop bound for rows i < n-1, and columns j < n-1)
    movq    %rsi, %r14
    subq    $1, %r14

    # Load 0.2 into ymm15 and xmm15
    vmovupd .LC0(%rip), %ymm15
    vmovsd  .LC1(%rip), %xmm15

.Lhalf_loop:
    testq   %r12, %r12
    je      .Ldone

    # Initialize row pointers for i=1
    # r10: src row i   = rdx + 8*n
    # rbx: src row i-1 = rdx
    # r12: src row i+1 = rdx + 16*n  (but r12 is being used as half-step counter!)
    # We need to reorganize. Let's use different registers.

    # Let's redo: use r10 for src row i, r11 for dst row i
    # rbx for src row i-1, r12 for src row i+1
    # But r12 holds the half-step counter. Let's save it differently.
    # Actually, let's use rdi as the half-step counter (we already converted it)
    # and use r12 for src row i+1.

    # Reset: rdi = 2 * tsteps
    # We'll use rdi as the half-step counter
    # rbx = 8*n (row stride)
    # r14 = n-1

    # Initialize for i=1
    leaq    (%rdx,%rbx), %r10       # src row 1 = A + 8*n
    movq    %rdx, %r12               # src row 0 = A (i-1 when i=1)
    leaq    (%rdx,%rbx,2), %r11      # Wait, r11 is for dst. Let me reorganize.

    # Let me use:
    # r10 = src row i
    # rbx = 8*n (stride, kept constant)
    # r12 = src row i-1
    # r8  = src row i+1
    # r11 = dst row i
    # r14 = n-1
    # rdi = half-step counter
    # rsi = n

    # For i=1:
    # src row i = rdx + 8*n  -> r10
    # src row i-1 = rdx      -> r12
    # src row i+1 = rdx + 16*n -> r8
    # dst row i = rcx + 8*n  -> r11

    leaq    (%rdx,%rbx), %r10
    movq    %rdx, %r12
    leaq    (%rdx,%rbx,2), %r8
    leaq    (%rcx,%rbx), %r11

    movq    $1, %r9                  # r9 = row index i, starting at 1

.Lrow_loop:
    cmpq    %r14, %r9
    jge     .Lhalf_done

    # Vector part: j from 1 to (n-4)-1 in steps of 4, i.e., while j < n-4
    # rax = n - 4
    movq    %rsi, %rax
    subq    $4, %rax

    movq    $1, %r13                 # r13 = column index j for vector loop

.Lvector_loop:
    cmpq    %rax, %r13
    jge     .Lscalar_part

    # offset = 8 * j
    movq    %r13, %rax
    salq    $3, %rax

    # Load 5 vectors
    vmovupd (%r10,%rax), %ymm0
    vmovupd -8(%r10,%rax), %ymm1
    vmovupd 8(%r10,%rax), %ymm2
    vmovupd (%r8,%rax), %ymm3
    vmovupd (%r12,%rax), %ymm4

    # Sum
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0

    # Multiply by 0.2
    vmulpd  %ymm15, %ymm0, %ymm0

    # Store
    vmovupd %ymm0, (%r11,%rax)

    addq    $4, %r13
    jmp     .Lvector_loop

.Lscalar_part:
    # Scalar part: j from r13 to n-2, while j < n-1
    cmpq    %r14, %r13
    jge     .Lrow_end

.Lscalar_loop:
    movq    %r13, %rax
    salq    $3, %rax

    movsd   (%r10,%rax), %xmm0
    movsd   -8(%r10,%rax), %xmm1
    movsd   8(%r10,%rax), %xmm2
    movsd   (%r8,%rax), %xmm3
    movsd   (%r12,%rax), %xmm4

    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0

    vmulsd  %xmm15, %xmm0, %xmm0

    movsd   %xmm0, (%r11,%rax)

    addq    $1, %r13
    cmpq    %r14, %r13
    jl      .Lscalar_loop

.Lrow_end:
    # Advance to next row
    addq    %rbx, %r10
    addq    %rbx, %r12
    addq    %rbx, %r8
    addq    %rbx, %r11
    addq    $1, %r9

    cmpq    %r14, %r9
    jl      .Lrow_loop

.Lhalf_done:
    # Swap src and dst
    movq    %rcx, %r10
    movq    %rdx, %rcx
    movq    %r10, %rdx

    subq    $1, %rdi
    jmp     .Lhalf_loop

.Ldone:
    popq    %r12
    popq    %rbx
    vzeroupper
    ret

    .section .rodata
    .align 32
.LC0:
    .double 0.2
    .double 0.2
    .double 0.2
    .double 0.2
    .align 8
.LC1:
    .double 0.2
    .section .note.GNU-stack,"",@progbits
