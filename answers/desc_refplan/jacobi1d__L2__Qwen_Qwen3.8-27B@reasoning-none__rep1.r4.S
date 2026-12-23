.text
.globl jacobi1d
.type jacobi1d, @function

.section .rodata
.align 16
.Lthree:
    .double 3.0
    .double 3.0
    .double 3.0
    .double 3.0

.section .text
jacobi1d:
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    # Convert to half-steps: 2 * tsteps
    addq %rdi, %rdi              # rdi = 2 * tsteps

    # Load the constant 3.0 (broadcast to 4 lanes) into ymm2
    vmovapd .Lthree(%rip), %ymm2

    # Compute loop bounds
    # r9 = n - 1 (interior loop runs while i < n-1, i.e., i <= n-2)
    movq %rsi, %r9
    decq %r9

    # r8 = 1 + ((n-2) & -4)  -- vector loop bound
    # Interior elements are 1 to n-2 (inclusive), count = n-2
    # We process in chunks of 4 starting from i=1
    # The last chunk starting at i=1+k*4 must satisfy 1+k*4+3 <= n-2
    # i.e., 4+k*4 <= n-3, k*4 <= n-7, k <= (n-7)/4
    # So max i for vector = 1 + 4 * floor((n-4)/4) but we need 4 elements
    # Actually, we need i, i+1, i+2, i+3 all in [1, n-2]
    # So i+3 <= n-2 => i <= n-5
    # Also i >= 1
    # So vector loop runs for i = 1, 5, 9, ... while i <= n-5
    # But we want aligned to 4, so i = 1, 5, 9, ...
    # Let's compute: max_i_vec such that i+3 <= n-2 => i <= n-5
    # And i must be 1 mod 4 (since we start at 1 and step by 4)
    # So r8 should be the largest i such that i <= n-5 and i ≡ 1 (mod 4)
    # Alternatively, r8 = 1 + 4 * floor((n-6)/4) if n >= 6, else no vector
    # Let's think differently: number of interior elements = n-2
    # We can vector-process floor((n-2)/4) chunks of 4
    # Last chunk starts at i = 1 + 4*(floor((n-2)/4)-1)
    # So r8 = 1 + 4*floor((n-2)/4)
    # If (n-2) < 4, then floor = 0, r8 = 1, but we shouldn't vector if n-2 < 4
    
    # Let's compute: vec_chunks = (n-2) >> 2
    # r8 = 1 + 4 * vec_chunks
    # If vec_chunks == 0, r8 = 1, and the vector loop won't execute since 1 < r8 is false
    # Wait, if n=3, n-2=1, vec_chunks=0, r8=1, vector loop: i=1, 1<1 is false, so no vector
    # If n=4, n-2=2, vec_chunks=0, r8=1, no vector
    # If n=5, n-2=3, vec_chunks=0, r8=1, no vector
    # If n=6, n-2=4, vec_chunks=1, r8=5, vector loop: i=1, 1<5 true, process 1-4, i=5, 5<5 false
    # But wait, for n=6, interior is 1,2,3,4. Processing i=1 gives dst[1..4] from src[0..5]
    # But src[4] and src[5] are boundary and last interior, that's fine.
    # However, dst[4] is interior (n-2=4), so it's OK to write.
    
    movq %rsi, %rax
    subq $2, %rax
    sarq $2, %rax                 # vec_chunks = (n-2) >> 2
    leaq (,%rax,4), %rax          # rax = 4 * vec_chunks
    addq $1, %rax                 # r8 = 1 + 4 * vec_chunks
    movq %rax, %r8

    # Main loop over half-steps
    testq %rdi, %rdi
    jz .Ldone

.Louter_loop:
    # Vector part: process 4 doubles at a time, i from 1 while i < r8
    movq $1, %rax

.Lvec_loop:
    cmpq %r8, %rax
    jge .Lvec_done

    # Load three vectors:
    #   src[i-1..i+2] at (rdx + 8*(i-1)) = rdx - 8 + 8*i
    #   src[i..i+3]   at (rdx + 8*i)
    #   src[i+1..i+4] at (rdx + 8*i + 8)
    vmovupd -8(%rax, %rdx, 8), %ymm0   # src[i-1..i+2]
    vmovupd (%rax, %rdx, 8), %ymm1     # src[i..i+3]
    vmovupd 8(%rax, %rdx, 8), %ymm3    # src[i+1..i+4]

    # Sum the three vectors
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm3, %ymm0, %ymm0

    # Divide by 3.0
    vdivpd %ymm2, %ymm0, %ymm0

    # Store to dst[i..i+3]
    vmovupd %ymm0, (%rax, %rcx, 8)

    addq $4, %rax
    jmp .Lvec_loop

.Lvec_done:
    # Scalar part: process remaining interior elements
    # rax is either 1 (if vector part didn't run) or r8 (if it did)
    # We need to process from rax up to but not including r9
    cmpq %r9, %rax
    jge .Lscalar_done

.Lscalar_loop:
    # dst[rax] = (src[rax-1] + src[rax] + src[rax+1]) / 3.0
    movsd -8(%rax, %rdx, 8), %xmm0   # src[i-1]
    addsd (%rax, %rdx, 8), %xmm0     # + src[i]
    addsd 8(%rax, %rdx, 8), %xmm0    # + src[i+1]
    divsd .Lthree(%rip), %xmm0       # / 3.0

    movsd %xmm0, (%rax, %rcx, 8)

    incq %rax
    cmpq %r9, %rax
    jl .Lscalar_loop

.Lscalar_done:
    # Swap source and destination pointers
    xchgq %rdx, %rcx

    # Decrement half-step counter
    decq %rdi
    jnz .Louter_loop

.Ldone:
    vzeroupper
    ret

.size jacobi1d, .-jacobi1d
