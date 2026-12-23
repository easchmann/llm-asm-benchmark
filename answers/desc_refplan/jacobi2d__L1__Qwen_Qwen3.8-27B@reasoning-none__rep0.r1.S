    .text
    .globl jacobi2d
    .type jacobi2d, @function

jacobi2d:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    # Convert tsteps to 2*tsteps half-steps
    salq    $1, %rdi

    # r13 = 8 * n
    movq    %rsi, %r13
    salq    $3, %r13

    # r14 = n - 1 (for loop termination checks)
    movq    %rsi, %r14
    subq    $1, %r14

    # rax = vector end: 1 + ((n - 2) & -4)
    # i.e., the largest column index j (1-based, stepping by 4 from 1) such that j < n-1
    # j starts at 1, next at 5, etc. We process j, j+1, j+2, j+3.
    # Need j+3 < n-1 => j < n-4
    # So vector loop runs while j < n-4, but we want j values 1, 5, 9, ...
    # Let's compute the last j for vector: largest j ≡ 1 (mod 4) such that j < n-4
    # Actually, let's use: rax = 1 + (((n-2)-1) & -4) = 1 + ((n-3) & -4)
    # But we need j such that the 4 elements j..j+3 are all <= n-2
    # So j+3 <= n-2 => j <= n-5
    # And j >= 1, j ≡ 1 (mod 4)
    # The condition in the loop is j < rax_end where rax_end ensures we stop before j would exceed n-5
    # Let's just compute: if n <= 5, no vector part. Otherwise, vector_end = 1 + ((n-6) & -4) + 4? 
    # Simpler: the scalar loop handles j from rax_vec to n-2.
    # Vector part handles j = 1, 5, 9, ... up to but not including the first j where j+3 > n-2
    # j+3 > n-2 => j > n-5
    # So vector part: j < n-4 (since j is integer, j <= n-5)
    # But j must be ≡ 1 mod 4. So the vector loop condition is: j < n-4, step 4.
    # Wait, if n=6, n-4=2, j starts at 1, 1<2 is true, process j=1 (cols 1-4, need col 4 <= n-2=4, OK). Next j=5, 5<2 false. Good.
    # If n=5, n-4=1, j=1, 1<1 false. No vector part. Scalar handles j=1,2,3 (cols 1-3, n-2=3). Good.
    # If n=7, n-4=3, j=1, 1<3 true, process j=1 (cols 1-4, n-2=5, OK). j=5, 5<3 false. Scalar handles j=5 (col 5, n-2=5). Good.
    # So rax_vec_end = n - 4.

    movq    %rsi, %rax
    subq    $4, %rax
    # If rax < 1, vector part is empty
    # Store this in rax for the vector loop condition

half_loop:
    testq   %rdi, %rdi
    je      .Ldone

    # Initialize row pointers for i=1
    # src row i:   rdx + 8*n
    # src row i-1: rdx
    # src row i+1: rdx + 16*n
    # dst row i:   rcx + 8*n
    leaq    (%rdx,%r13), %r10
    movq    %rdx, %rbx
    leaq    (%rdx,%r13,2), %r12
    leaq    (%rcx,%r13), %r11

    movq    $1, %r8

row_loop:
    cmpq    %r14, %r8
    jge     .Lhalf_done

    # rax = n - 4 for vector loop end
    movq    %rsi, %rax
    subq    $4, %rax

    movq    $1, %r9

vector_loop:
    cmpq    %rax, %r9
    jge     .Lscalar_part

    # j = r9, compute 8*j
    movq    %r9, %rax
    salq    $3, %rax

    # Load 5 vectors
    vmovupd (%r10,%rax), %ymm0
    vmovupd -8(%r10,%rax), %ymm1
    vmovupd 8(%r10,%rax), %ymm2
    vmovupd (%r12,%rax), %ymm3
    vmovupd (%rbx,%rax), %ymm4

    # Sum
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0

    # Multiply by 0.2
    vmovupd .LC0(%rip), %ymm15
    vmulpd  %ymm15, %ymm0, %ymm0

    # Store
    vmovupd %ymm0, (%r11,%rax)

    addq    $4, %r9
    jmp     vector_loop

.Lscalar_part:
    # Scalar part: j from r9 to n-2
    # r9 is now >= n-4 (from vector loop) or still 1 if no vector part
    # We need j < n-1, i.e., j <= n-2
    cmpq    %r14, %r9
    jge     .Lrow_end

scalar_loop:
    movq    %r9, %rax
    salq    $3, %rax

    movsd   (%r10,%rax), %xmm0
    movsd   -8(%r10,%rax), %xmm1
    movsd   8(%r10,%rax), %xmm2
    movsd   (%r12,%rax), %xmm3
    movsd   (%rbx,%rax), %xmm4

    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0

    vmovsd  .LC1(%rip), %xmm15
    vmulsd  %xmm15, %xmm0, %xmm0

    movsd   %xmm0, (%r11,%rax)

    addq    $1, %r9
    cmpq    %r14, %r9
    jl      scalar_loop

.Lrow_end:
    # Advance to next row
    addq    %r13, %r10
    addq    %r13, %rbx
    addq    %r13, %r12
    addq    %r13, %r11
    addq    $1, %r8

    cmpq    %r14, %r8
    jl      row_loop

.Lhalf_done:
    # Swap src and dst
    movq    %rcx, %r14
    movq    %rdx, %rcx
    movq    %r14, %rdx

    subq    $1, %rdi
    jmp     half_loop

.Ldone:
    popq    %r14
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
