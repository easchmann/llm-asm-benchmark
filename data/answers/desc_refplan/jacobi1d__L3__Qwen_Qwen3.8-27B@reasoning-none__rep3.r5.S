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
    # We will do 2 * tsteps half-steps.
    # Each half-step: read from src (rdx), write to dst (rcx), then swap.
    # But wait: the problem says "replace every interior element of B by ... of A ... then replace every interior element of A by ... of B".
    # So first: A -> B (interior). Then: B -> A (interior).
    # So:
    # Half-step 1: src = A, dst = B.
    # Half-step 2: src = B, dst = A.
    # After each half-step, swap src and dst pointers.
    
    movq %rsi, %r8
    subq $1, %r8
    # r8 = n - 1, the last index to process (exclusive? no, we process i < r8)
    # Actually, interior elements are 1 to n-2 inclusive.
    # So the last interior index is n-2.
    # We process i where 1 <= i <= n-2.
    # In the loop, we want i to go from 1 to n-2 inclusive.
    # So we can use a loop that continues while i < n-1 (since n-1 is exclusive bound for i <= n-2).
    # Let's set r9 = n - 1. Then loop while rax < r9.
    movq %rsi, %r9
    subq $1, %r9
    # r9 = n - 1

    # rdi = number of half-steps = 2 * tsteps
    shlq $1, %rdi

    # Vector part end: r8_vec
    # We process blocks of 4 starting at i=1.
    # Valid i for vector: i, i+1, i+2, i+3 must all be in [1, n-2].
    # So i+3 <= n-2 => i <= n-5.
    # Also i >= 1.
    # The vector loop starts at i=1 and increments by 4.
    # We continue while i <= n-5.
    # Equivalent: i < n-4? No.
    # Let's compute r8_vec as the exclusive upper bound for i.
    # We want the largest i_start such that i_start + 3 <= n-2.
    # i_start <= n-5.
    # The loop condition: i < r8_vec.
    # So r8_vec should be the smallest multiple-of-4-aligned value (relative to start 1) that is greater than the max valid i_start.
    # Max valid i_start: largest i of form 1+4k such that 1+4k <= n-5.
    # As computed before: r8_vec = 1 + ((n-2) & -4) ? Let's re-verify.
    # n=6: max i_start=1. r8_vec=5. 1+((6-2)&-4)=1+4=5. OK.
    # n=5: max i_start: 1+4k <= 0? No. So no vector.
    # n=5: n-5=0. No i_start >=1 satisfies i_start<=0. So vector loop shouldn't run.
    # r8_vec = 1 + ((5-2)&-4) = 1 + (3&-4)=1+0=1.
    # Loop: i=1, 1 < 1? No. Correct.
    # n=4: n-5=-1. No vector.
    # r8_vec = 1 + ((4-2)&-4) = 1+0=1. i=1 < 1? No. Correct.
    # n=9: n-5=4. max i_start: 1, 5? 5<=4 no. So only 1.
    # r8_vec = 1+((9-2)&-4)=1+(7&-4)=1+4=5.
    # Loop: i=1 (1<5 yes), then i=5 (5<5 no). Correct.
    # n=10: n-5=5. max i_start: 1, 5.
    # r8_vec = 1+((10-2)&-4)=1+(8&-4)=1+8=9.
    # Loop: i=1 (yes), i=5 (yes), i=9 (no). Correct.
    
    movq %rsi, %r10
    subq $2, %r10
    andq $-4, %r10
    leaq 1(%r10), %r8_vec

    # ymm2 = 3.0 broadcast
    vmovapd .Ljacobi1d_three3(%rip), %ymm2

    testq %rdi, %rdi
    jz .Ljacobi1d_done

.Ljacobi1d_halfstep_loop:
    # Vector part
    movq $1, %rax
    cmpq %r8_vec, %rax
    jge .Ljacobi1d_scalar_start

.Ljacobi1d_vec_loop:
    # r11 = 8 * rax
    movq %rax, %r11
    shlq $3, %r11

    # Load src[i-1..i+2] from rdx + 8*i - 8
    # Load src[i..i+3]   from rdx + 8*i
    # Load src[i+1..i+4] from rdx + 8*i + 8
    vmovupd -8(%rdx, %r11), %ymm0
    vmovupd (%rdx, %r11), %ymm1
    vmovupd 8(%rdx, %r11), %ymm3

    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm3, %ymm0, %ymm0
    vdivpd %ymm2, %ymm0, %ymm0

    vmovupd %ymm0, (%rcx, %r11)

    addq $4, %rax
    cmpq %r8_vec, %rax
    jl .Ljacobi1d_vec_loop

.Ljacobi1d_scalar_start:
    # rax is now >= r8_vec (or 1 if r8_vec <= 1)
    # We need to process from rax to r9-1 (i.e., i < r9)
    # But if rax < 1, set to 1. However, rax starts at 1 or r8_vec >= 1, so rax >= 1 always.
    # Check if rax < r9
    cmpq %r9, %rax
    jge .Ljacobi1d_swap

.Ljacobi1d_scalar_loop:
    movq %rax, %r11
    shlq $3, %r11

    # Load src[i-1], src[i], src[i+1]
    vmovsd -8(%rdx, %r11), %xmm0
    vmovsd (%rdx, %r11), %xmm1
    vmovsd 8(%rdx, %r11), %xmm3

    vaddsd %xmm1, %xmm0, %xmm0
    vaddsd %xmm3, %xmm0, %xmm0
    vmovsd .Ljacobi1d_three1(%rip), %xmm1
    vdivsd %xmm1, %xmm0, %xmm0

    vmovsd %xmm0, (%rcx, %r11)

    addq $1, %rax
    cmpq %r9, %rax
    jl .Ljacobi1d_scalar_loop

.Ljacobi1d_swap:
    xchgq %rdx, %rcx
    decq %rdi
    jnz .Ljacobi1d_halfstep_loop

.Ljacobi1d_done:
    vzeroupper
    ret
