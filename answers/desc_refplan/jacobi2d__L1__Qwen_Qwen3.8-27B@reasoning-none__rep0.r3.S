    .text
    .globl jacobi2d
    .type jacobi2d, @function

jacobi2d:
    pushq   %rbx
    pushq   %r12
    pushq   %r13

    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    # Convert tsteps to 2*tsteps half-steps
    # Use r12 as half-step counter (callee-saved, already pushed)
    salq    $1, %rdi                # rdi = 2 * tsteps

    # rbx = 8 * n (row stride in bytes)
    salq    $3, %rsi                # rsi = 8 * n
    movq    %rsi, %rbx              # rbx = 8 * n (keep n original? no, we lost it)
    
    # Wait, we need n for the column loop bounds. Let's save n first.
    # Actually, rsi is n. Let's save it.
    # Let me restart the register allocation properly.
    # 
    # Original: rdi=tsteps, rsi=n, rdx=A, rcx=B
    # We need to preserve rsi (n) for the inner loops.
    # Let's move n to a callee-saved register.

    # Let me redo the beginning
    popq    %r13
    popq    %r12
    popq    %rbx

    pushq   %rbx
    pushq   %r12
    pushq   %r13

    # Save n in r13
    movq    %rsi, %r13              # r13 = n

    # Half-step counter in rdi (2 * tsteps)
    salq    $1, %rdi                # rdi = 2 * tsteps

    # Row stride in rbx (8 * n)
    salq    $3, %r13
    movq    %r13, %rbx              # rbx = 8 * n

    # n-1 in r12 (loop bound for rows and columns)
    movq    %r13, %r12
    sarq    $3, %r12                # r12 = n
    decq    %r12                    # r12 = n - 1

    # Load 0.2 into ymm15
    vmovupd .LC0(%rip), %ymm15
    vmovsd  .LC1(%rip), %xmm15

.Lhalf_loop:
    testq   %rdi, %rdi
    je      .Ldone

    # Initialize row pointers for i=1
    # Source: rdx, Destination: rcx
    # r10 = src row i   = rdx + 8*n  (i=1)
    # r12 is n-1, so we can't use it. Let's use r8 for src row i+1, r9 for row index.
    # Actually, let's use:
    # r10 = src row i
    # r11 = dst row i
    # r12 = n-1 (bound)
    # r8  = src row i-1
    # r9  = src row i+1
    # rbx = 8*n (stride)

    leaq    (%rdx,%rbx), %r10       # src row 1
    movq    %rdx, %r8               # src row 0
    leaq    (%rdx,%rbx,2), %r9      # src row 2
    leaq    (%rcx,%rbx), %r11       # dst row 1

    movq    $1, %r14                 # r14 = row index i, starting at 1

.Lrow_loop:
    cmpq    %r12, %r14
    jge     .Lhalf_done

    # Vector part: process 4 doubles at a time
    # Start at j=1, end when j >= n-1
    # Vector step is 4, so we need j < n-1 and j % 4 == 1? No, just iterate.
    # Actually, the plan says: j from 1 while j < rax, step 4
    # where rax = 1 + ((n - 2) & -4) = 1 + floor((n-2)/4)*4
    
    # Let's compute the vector end
    # n-2 in rax
    movq    %r13, %rax              # r13 was n, but we overwrote it with 8*n? No, rbx = 8*n, r13 = n still? 
    # Wait, I did: salq $3, %r13; movq %r13, %rbx. So r13 is now 8*n!
    # I need n back. Let me use a different register for n.
    
    # Let me redo this more carefully.
    popq    %r13
    popq    %r12
    popq    %rbx

    pushq   %rbx
    pushq   %r12
    pushq   %r13

    # r13 = n
    movq    %rsi, %r13
    # r12 = n - 1
    decq    %r13
    movq    %r13, %r12
    # rbx = 8 * n
    movq    %rsi, %rax
    salq    $3, %rax
    movq    %rax, %rbx
    # rdi = 2 * tsteps
    salq    $1, %rdi

    # Load 0.2
    vmovupd .LC0(%rip), %ymm15
    vmovsd  .LC1(%rip), %xmm15

.Lhalf_loop:
    testq   %rdi, %rdi
    je      .Ldone

    # r10 = src row i, r8 = src row i-1, r9 = src row i+1, r11 = dst row i
    leaq    (%rdx,%rbx), %r10
    movq    %rdx, %r8
    leaq    (%rdx,%rbx,2), %r9
    leaq    (%rcx,%rbx), %r11

    movq    $1, %r14

.Lrow_loop:
    cmpq    %r12, %r14
    jge     .Lhalf_done

    # Vector part
    # j starts at 1, step by 4
    # End condition: j + 4 <= n-1? No, we process 4 elements starting at j.
    # The last valid start is j <= n-1-3 = n-4.
    # So loop while j <= n-4, i.e., j < n-3.
    # But the plan says: while j < rax, where rax = 1 + ((n-2) & -4)
    # Let's just use: while j + 3 < n-1, i.e., j < n-4
    
    movq    %r13, %rax
    subq    $4, %rax                # rax = n - 4

    movq    $1, %r15                 # r15 = j (column index for vector)

.Lvector_loop:
    cmpq    %rax, %r15
    jge     .Lscalar_part

    # offset = 8 * j
    leaq    (%r15,8), %rax          # rax = 8 * j

    # Load 5 vectors
    vmovupd (%r10,%rax), %ymm0
    vmovupd -8(%r10,%rax), %ymm1
    vmovupd 8(%r10,%rax), %ymm2
    vmovupd (%r9,%rax), %ymm3
    vmovupd (%r8,%rax), %ymm4

    # Sum
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0

    # Multiply by 0.2
    vmulpd  %ymm15, %ymm0, %ymm0

    # Store
    vmovupd %ymm0, (%r11,%rax)

    addq    $4, %r15
    jmp     .Lvector_loop

.Lscalar_part:
    # Scalar part: j from r15 to n-2
    cmpq    %r12, %r15
    jge     .Lrow_end

.Lscalar_loop:
    leaq    (%r15,8), %rax

    movsd   (%r10,%rax), %xmm0
    movsd   -8(%r10,%rax), %xmm1
    movsd   8(%r10,%rax), %xmm2
    movsd   (%r9,%rax), %xmm3
    movsd   (%r8,%rax), %xmm4

    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0

    vmulsd  %xmm15, %xmm0, %xmm0

    movsd   %xmm0, (%r11,%rax)

    addq    $1, %r15
    cmpq    %r12, %r15
    jl      .Lscalar_loop

.Lrow_end:
    # Advance to next row
    addq    %rbx, %r10
    addq    %rbx, %r8
    addq    %rbx, %r9
    addq    %rbx, %r11
    addq    $1, %r14

    cmpq    %r12, %r14
    jl      .Lrow_loop

.Lhalf_done:
    # Swap src and dst
    xchgl   %edx, %ecx              # Swap lower 32 bits, but we need 64-bit swap
    # Use a temporary
    movq    %rcx, %r10
    movq    %rdx, %rcx
    movq    %r10, %rdx

    decq    %rdi
    jmp     .Lhalf_loop

.Ldone:
    popq    %r13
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
