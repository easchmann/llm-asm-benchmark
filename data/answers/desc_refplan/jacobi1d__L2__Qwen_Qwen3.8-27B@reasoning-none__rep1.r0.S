.text
.globl jacobi1d
.type jacobi1d, @function

.section .rodata
.align 8
.Lthree:
    .dword 0x4008000000000000   # 3.0 as double
    .dword 0x4008000000000000   # broadcast to 4 lanes -> 32 bytes

jacobi1d:
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    # Convert to half-steps: 2 * tsteps
    lea rdi, [rdi + rdi]       # rdi = 2 * tsteps

    # Load the constant 3.0 into ymm2
    vmovapd ymm2, .Lthree(%rip)

    # Compute loop bounds
    # r8 = vector end: 1 + ((n-2) & -4)
    # We want i to go from 1 to r8-1 in steps of 4 (for the vector part)
    # The interior elements are 1 to n-2 (inclusive), so count = n-2
    # Vector handles full groups of 4 starting at i=1
    # r8 = 1 + ((n-2) & -4) means vector runs while i < r8
    # Scalar handles remaining elements from max(r8, 1) to n-2

    mov rax, rsi               # rax = n
    dec rax                     # rax = n-1
    mov r9, rax                 # r9 = n-1 (end of interior, last interior index is n-2, but we compare i < n-1)

    # Compute r8: vector end bound
    # n-2 elements to process (indices 1 to n-2)
    mov rax, rsi
    sub rax, 2                  # rax = n-2
    # Round down to multiple of 4
    and rax, -4                 # rax = (n-2) & -4
    add rax, 1                  # rax = 1 + ((n-2) & -4)
    mov r8, rax                 # r8 = vector end

    # Main loop over half-steps
    test rdi, rdi
    jz .Ldone

.Louter_loop:
    # Vector part: process 4 doubles at a time
    # i starts at 1, while i < r8
    mov rax, 1

.Lvec_loop:
    # Check if we have at least 4 elements remaining
    cmp rax, r8
    jge .Lvec_done

    # src = rdx, dst = rcx
    # Load src[i-1..i+2], src[i..i+3], src[i+1..i+4]
    # Address base: rdx + 8*i
    lea r10, [rdx + rax*8]     # r10 = &src[i]

    # src[i-1] is at r10 - 8
    vmovapd ymm0, -8(%rax, rdx)   # src[i-1..i+2]
    vmovapd ymm1, (%rax, rdx)     # src[i..i+3]
    vmovapd ymm3, 8(%rax, rdx)    # src[i+1..i+4]

    # Add them: (src[i-1..i+2] + src[i..i+3] + src[i+1..i+4])
    vaddpd ymm0, ymm1, ymm0      # ymm0 = first two added
    vaddpd ymm0, ymm3, ymm0      # ymm0 = all three added

    # Divide by 3.0
    vdivpd ymm0, ymm2, ymm0

    # Store to dst[i..i+3]
    vmovapd ymm0, (%rax, rcx)

    # Increment i by 4
    add rax, 4
    jmp .Lvec_loop

.Lvec_done:
    # Scalar part: process remaining elements from rax to n-2 (inclusive)
    # rax is now >= r8, or rax = 1 if r8 <= 1
    # Actually, if n-2 < 4, r8 might be 1, so rax starts at 1
    # Let's set rax to max(rax, 1) and go while rax < r9 (r9 = n-1)

    # If rax < 1, set to 1 (shouldn't happen since we started at 1 and added)
    # Process while rax < r9 (i.e., rax <= n-2)
.Lscalar_loop:
    cmp rax, r9
    jge .Lscalar_done

    # dst[rax] = (src[rax-1] + src[rax] + src[rax+1]) / 3.0
    movsd xmm0, -8(%rax, rdx)   # src[i-1]
    addsd xmm0, (%rax, rdx)     # + src[i]
    addsd xmm0, 8(%rax, rdx)    # + src[i+1]
    divsd xmm0, .Lthree(%rip)   # / 3.0

    movsd (%rax, rcx), xmm0

    inc rax
    jmp .Lscalar_loop

.Lscalar_done:
    # Swap source and destination
    xchg rdx, rcx

    # Decrement half-step counter
    dec rdi
    jnz .Louter_loop

.Ldone:
    vzeroupper
    ret

.size jacobi1d, .-jacobi1d
