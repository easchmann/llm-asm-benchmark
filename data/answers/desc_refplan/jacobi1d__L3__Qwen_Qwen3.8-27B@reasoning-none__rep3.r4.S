.text
.globl jacobi1d
.type jacobi1d, @function

.section .rodata
.align 8
.Ljacobi1d_three3:
    .double 3.0, 3.0, 3.0, 3.0
.Ljacobi1d_three1:
    .double 3.0

.text
jacobi1d:
    # tsteps in rdi, n in rsi, A in rdx, B in rcx
    # rdi = 2 * tsteps (half-steps)
    shlq $1, %rdi

    # r8 = 1 + ((n - 2) & -4)
    # This is the end of the vector part (exclusive for the start index i).
    # The vector loop processes i, i+1, i+2, i+3.
    # It reads src[i-1] ... src[i+4].
    # We need i+4 <= n-1 => i <= n-5.
    # The condition for the loop is i < r8.
    # So we need r8 to be the smallest value > (last valid i) that is congruent to 1 mod 4?
    # No, the step is 4. Start at 1.
    # Indices: 1, 5, 9, ...
    # We want to process a block starting at i if i <= n-5.
    # So the largest i is n-5.
    # The loop continues while i < r8.
    # If the last processed i is I_last, the next i is I_last + 4.
    # We want I_last + 4 >= r8.
    # And I_last <= n-5.
    # So r8 should be I_last + 4.
    # I_last is the largest number of the form 1+4k such that 1+4k <= n-5.
    # 4k <= n-6 => k <= (n-6)/4.
    # I_last = 1 + 4 * floor((n-6)/4).
    # r8 = 5 + 4 * floor((n-6)/4).
    
    # Alternatively, r8 = 1 + ((n-2) & -4) ?
    # Let's check n=6. n-5=1. I_last=1. r8=5.
    # (6-2)&-4 = 4&-4 = 4. 1+4=5. Correct.
    # n=7. n-5=2. I_last=1. r8=5.
    # (7-2)&-4 = 5&-4 = 4. 1+4=5. Correct.
    # n=8. n-5=3. I_last=1. r8=5.
    # (8-2)&-4 = 6&-4 = 4. 1+4=5. Correct.
    # n=9. n-5=4. I_last=1. r8=5.
    # (9-2)&-4 = 7&-4 = 4. 1+4=5. Correct.
    # n=10. n-5=5. I_last=5. r8=9.
    # (10-2)&-4 = 8&-4 = 8. 1+8=9. Correct.
    
    movq %rsi, %rax
    subq $2, %rax
    andq $-4, %rax
    leaq 1(%rax), %r8

    # r9 = n - 1
    movq %rsi, %r9
    subq $1, %r9

    # ymm2 = broadcast 3.0
    vmovapd .Ljacobi1d_three3(%rip), %ymm2

    # If no half-steps, just return
    testq %rdi, %rdi
    jz .Ljacobi1d_done

.Ljacobi1d_halfstep_loop:
    # Vector part
    # Start i = 1
    movq $1, %rax
    cmpq %rax, %r8
    jge .Ljacobi1d_scalar_start

.Ljacobi1d_vec_loop:
    # r10 = 8 * rax
    movq %rax, %r10
    shlq $3, %r10

    # Load src[i-1..i+2] from rdx + 8*i - 8
    # Load src[i..i+3]   from rdx + 8*i
    # Load src[i+1..i+4] from rdx + 8*i + 8
    vmovupd -8(%rdx, %r10), %ymm0
    vmovupd (%rdx, %r10), %ymm1
    vmovupd 8(%rdx, %r10), %ymm3

    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm3, %ymm0, %ymm0
    vdivpd %ymm2, %ymm0, %ymm0

    vmovupd %ymm0, (%rcx, %r10)

    addq $4, %rax
    cmpq %rax, %r8
    jl .Ljacobi1d_vec_loop

.Ljacobi1d_scalar_start:
    # rax is now >= 1, proceed to scalar if rax < r9
    cmpq %rax, %r9
    jge .Ljacobi1d_swap

.Ljacobi1d_scalar_loop:
    movq %rax, %r10
    shlq $3, %r10

    vmovsd -8(%rdx, %r10), %xmm0
    vmovsd (%rdx, %r10), %xmm1
    vmovsd 8(%rdx, %r10), %xmm3

    vaddsd %xmm1, %xmm0, %xmm0
    vaddsd %xmm3, %xmm0, %xmm0
    vmovsd .Ljacobi1d_three1(%rip), %xmm1
    vdivsd %xmm1, %xmm0, %xmm0

    vmovsd %xmm0, (%rcx, %r10)

    addq $1, %rax
    cmpq %rax, %r9
    jl .Ljacobi1d_scalar_loop

.Ljacobi1d_swap:
    xchgq %rdx, %rcx
    decq %rdi
    jnz .Ljacobi1d_halfstep_loop

.Ljacobi1d_done:
    vzeroupper
    ret
