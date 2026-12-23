    .text
    .globl jacobi1d
    .type jacobi1d, @function

    .section .rodata
    .align 32
.Lconst3:
    .long 0x40080000
    .long 0x40080000
    .long 0x40080000
    .long 0x40080000

    .text

jacobi1d:
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    # Convert to half-steps: 2 * tsteps
    shl rdi, 1

    # Compute r8 = 1 + ((n - 2) & -4), the end of the vector part
    # r8 is the first index NOT processed by the vector loop
    # Interior indices: 1 to n-2 inclusive
    # Vector processes indices 1,2,3,... up to r8-1 (step 4)
    # So we want the largest multiple-of-4 count from index 1.
    # Number of interior elements = n - 2
    # We want to process as many groups of 4 as possible starting at index 1.
    # The vector loop runs while i < r8, with i starting at 1 and stepping by 4.
    # r8 = 1 + ((n-2) & -4) means: take n-2, round down to multiple of 4, add 1.
    # Example: n-2 = 10 => 10 & -4 = 8 => r8 = 9. Vector processes i=1,5 (i<9, step 4).
    # Wait, that's only 2 elements processed by vector (i=1 and i=5)? No, step 4 means i=1,5,9...
    # Let me reconsider. If we process 4 elements per iteration, we need i, i+1, i+2, i+3.
    # For i=1: process indices 1,2,3,4. For i=5: process 5,6,7,8.
    # So r8 should be such that the last full group of 4 fits within [1, n-2].
    # Number of elements = n-2. Number of full groups = (n-2) / 4 (floor).
    # Last index of last group = 1 + 4*floor((n-2)/4) - 1... hmm.
    # Let me think differently. We want i to go 1, 5, 9, ... and stop when i+3 > n-2, i.e., i > n-5.
    # So the vector loop continues while i <= n-5, i.e., i < n-4.
    # But we need i to be aligned: i = 1 + 4*k. So i < n-4 means 1+4k < n-4, 4k < n-5, k < (n-5)/4.
    # Maximum k = floor((n-6)/4) if n>=6, else no vector iterations.
    # Alternative: r8 = 1 + ((n-2) & -4). Let's check: n=6, n-2=4, 4&-4=4, r8=5. Vector: i=1, i<5, yes. i=5: i<5? No. So one iteration processing i=1 (elements 1,2,3,4). But n-2=4, so indices 1..4 are interior. Correct.
    # n=7: n-2=5, 5&-4=4, r8=5. i=1<5: process 1,2,3,4. i=5<5? No. Scalar handles i=5,6. Interior is 1..5. So index 5 and 6? Wait, n-2=5, so interior is 1..5. That's 5 elements. Vector does 1,2,3,4. Scalar does 5. But we also need index 5 to read src[4],src[5],src[6]. OK.
    # Wait, n=7 means indices 0..6, interior 1..5 (5 elements). r8=5. Vector processes i=1 (4 elements: 1,2,3,4). Scalar processes i=5. Good.
    # n=10: n-2=8, 8&-4=8, r8=9. i=1,5,9? i=9<9? No. So i=1,5. Processes 1,2,3,4 and 5,6,7,8. Interior is 1..8 (8 elements). Good.
    # n=11: n-2=9, 9&-4=8, r8=9. i=1,5. Processes 1-4, 5-8. Interior is 1..9. Scalar handles 9. Good.
    # n=5: n-2=3, 3&-4=0, r8=1. i=1<1? No. No vector. Scalar handles 1,2,3. Interior 1..3. Good.
    # n=4: n-2=2, 2&-4=0, r8=1. No vector. Scalar 1,2. Good.
    # n=3: n-2=1, 1&-4=0, r8=1. No vector. Scalar 1. Good.

    # r8 = 1 + ((n-2) & -4)
    mov rax, rsi
    dec rax          # rax = n-1
    dec rax          # rax = n-2
    and rax, -4      # rax = (n-2) & -4
    add rax, 1       # rax = 1 + ((n-2) & -4)
    mov r8, rax

    # r9 = n - 1, end of interior (scalar loop runs while rax < r9)
    lea r9, [rsi - 1]

    # Load 3.0 into ymm2
    vmovapd ymm2, .Lconst3(%rip)

    # Main loop over half-steps
.Lhalf_step:
    cmp rdi, 0
    jle .Ldone

    # Vector part: i from 1 while i < r8, step 4
    mov rax, 1
.Lvec_loop:
    cmp rax, r8
    jge .Lscalar_part

    # src = rdx, dst = rcx
    # i = rax
    # Addresses: src + 8*i - 8, src + 8*i, src + 8*i + 8
    mov r11, rax
    shl r11, 3       # r11 = 8*i
    lea r12, [rdx + r11 - 8]
    lea r13, [rdx + r11]
    lea r14, [rdx + r11 + 8]
    lea r15, [rcx + r11]

    vmovupd ymm0, (r12)
    vmovupd ymm1, (r13)
    vmovupd ymm3, (r14)

    vaddpd ymm0, ymm0, ymm1
    vaddpd ymm0, ymm0, ymm3
    vdivpd ymm0, ymm0, ymm2

    vmovupd ymm0, (r15)

    add rax, 4
    jmp .Lvec_loop

.Lscalar_part:
    # Scalar part: i from rax while i < r9
    # rax currently points to the first index not handled by vector
.Lscalar_loop:
    cmp rax, r9
    jge .Lswap

    mov r11, rax
    shl r11, 3       # r11 = 8*i
    lea r12, [rdx + r11 - 8]
    lea r13, [rdx + r11]
    lea r14, [rdx + r11 + 8]
    lea r15, [rcx + r11]

    movsd xmm0, (r12)
    movsd xmm1, (r13)
    addsd xmm0, xmm1
    movsd xmm1, (r14)
    addsd xmm0, xmm1

    movsd xmm1, .Lconst3(%rip)
    divsd xmm0, xmm1

    movsd (r15), xmm0

    inc rax
    jmp .Lscalar_loop

.Lswap:
    # Swap src and dst
    xchg rdx, rcx
    dec rdi
    jmp .Lhalf_step

.Ldone:
    vzeroupper
    ret

    .size jacobi1d, .-jacobi1d
