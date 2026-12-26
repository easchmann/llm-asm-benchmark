    .text
    .globl dot
    .type dot, @function

dot:
    # rdi = n, rsi = x, rdx = y
    # Returns result in xmm0

    # Save n in a register we can compare against
    mov     rcx, rdi          # rcx = n

    # Check if n >= 4
    cmp     rdi, 4
    jb      scalar_only       # if n < 4, skip vector part

    # Vector part: process 4 doubles at a time
    # Use ymm0 as accumulator
    vpxor   ymm0, ymm0, ymm0  # zero ymm0

    # rsi = x, rdx = y
    # We'll iterate with rdx pointing to y and rsi to x
    # Use rcx as count of remaining elements
    # We want to do floor(n/4) iterations of 4 elements each

    # Compute number of full groups of 4
    mov     rax, rdi          # rax = n
    and     rax, -4           # rax = n & -4 (largest multiple of 4 <= n)

    # Loop: process 4 elements at a time
    # rsi = x pointer, rdx = y pointer
    # Advance by 32 bytes (4 * 8) each iteration

    # Count iterations: rax / 4
    shr     rax, 3            # rax = (n & -4) / 8? No, we need /4 for double count
    # Actually, let's use a different approach. 
    # Let me reconsider: we have n elements. We do floor(n/4) vector iterations.
    # Each iteration processes 4 doubles = 32 bytes.

    # Let me redo this more carefully.
    # rax = n & -4 gives number of elements in full groups of 4
    # Number of iterations = (n & -4) / 4

    # Let me use a cleaner approach:
    # Use a counter for the number of 4-element groups

    # Reload rax as n
    mov     rax, rdi          # rax = n
    and     rax, -4           # rax = (n / 4) * 4
    shr     rax, 2            # rax = n / 4 (integer division, truncated)

    # Now rax is the number of vector iterations
    # rsi = x, rdx = y
    # Loop counter in rcx? No, we need rcx for scalar part later. Let's use r11 or just rax as counter.

    # Actually, let me use a dedicated counter. Let's use r8 as the loop counter.
    mov     r8, rax           # r8 = number of vector iterations

    vector_loop:
    test    r8, r8
    je      vector_done

    # Load 4 doubles from x (rsi) and y (rdx)
    vmulpd  ymm1, [rsi], 32
    vmulpd  ymm1, ymm1, [rdx], 32
    vaddpd  ymm0, ymm0, ymm1

    dec     r8
    jmp     vector_loop

vector_done:
    # Reduce ymm0 to scalar sum in xmm0
    # ymm0 has 4 doubles: [s3, s2, s1, s0]
    # Extract upper 128 bits
    vextractf128 xmm1, ymm0, 1   # xmm1 = [s3, s2]
    vaddpd   xmm0, xmm0, xmm1    # xmm0 = [s3+s1, s2+s0]

    # Now add the two lanes in xmm0
    # Use shufpd or just add low and high
    # Extract high 64 bits
    movhiaps xmm1, xmm0          # xmm1 = [s3+s1, s3+s1]
    vaddsd   xmm0, xmm0, xmm1    # xmm0 = (s0+s2) + (s1+s3)

    # Now handle remaining scalar elements: n % 4
    mov     rcx, rdi            # rcx = n
    and     rcx, 3              # rcx = n % 4
    test    rcx, rcx
    je      finish

    # rsi and rdx now point to the start of remaining elements
    # (they've been advanced by 32 * (n/4) bytes)

    scalar_loop:
    test    rcx, rcx
    je      finish

    vmulsd  xmm1, [rsi], 8
    vmulsd  xmm1, xmm1, [rdx], 8
    vaddsd  xmm0, xmm0, xmm1

    dec     rcx
    jmp     scalar_loop

finish:
    vzeroupper
    ret

scalar_only:
    # n < 4, so just do scalar loop
    # rdi = n, rsi = x, rdx = y
    vpxor   xmm0, xmm0, xmm0    # zero xmm0
    mov     rcx, rdi            # rcx = n

    scalar_loop2:
    test    rcx, rcx
    je      finish2

    vmulsd  xmm1, [rsi], 8
    vmulsd  xmm1, xmm1, [rdx], 8
    vaddsd  xmm0, xmm0, xmm1

    dec     rcx
    jmp     scalar_loop2

finish2:
    vzeroupper
    ret

    .size dot, .-dot
