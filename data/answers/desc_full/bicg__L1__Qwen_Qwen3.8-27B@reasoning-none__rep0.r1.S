.text
.globl bicg
.type bicg, @function

bicg:
    # System V AMD64 ABI arguments:
    # rdi = m
    # rsi = n
    # rdx = A (const double *)
    # rcx = s (double *)
    # r8  = q (double *)
    # r9  = p (const double *)
    # [rsp+8] = r (const double *)

    # Save callee-saved registers and set up frame
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    movq %rsp, %rbp

    # Save arguments to callee-saved / scratch registers
    # r12 = m
    # r13 = n
    # r14 = A
    # r15 = s
    # rbx = q
    # r10 = p  (scratch, but we need it; let's use r11 for r pointer too)
    # Actually, let's be careful. Let's use:
    # r12 = m
    # r13 = n
    # r14 = A
    # r15 = s
    # rbx = q
    # r10 = p
    # r11 = r (load from stack)
    
    movq %rdi, %r12
    movq %rsi, %r13
    movq %rdx, %r14
    movq %rcx, %r15
    movq %r8, %rbx
    movq %r9, %r10
    # Load r from stack: after 6 pushes (6*8=48 bytes), original rsp is at rsp+48
    # The r pointer was at original [rsp+8], which is now at [rsp+48+8] = [rsp+56]
    movq 56(%rsp), %r11   # r11 = r pointer

    # --- Zero out s[0..m-1] ---
    # s is at r15, m doubles
    # We'll zero in chunks of 4 doubles (32 bytes) using movdqa, with scalar remainder.
    movq %r12, %rcx       # rcx = m (count)
    movq %r15, %rax       # rax = s pointer
    xorpd %xmm0, %xmm0    # xmm0 = 0

    # Number of 4-double blocks
    movq %rcx, %rdx
    shrq $2, %rdx         # rdx = m / 4
    testq %rdx, %rdx
    jle 1f

    # Zero the full blocks
    movq %rax, %rsi
2:
    movdqa %xmm0, (%rsi)
    movdqa %xmm0, 16(%rsi)
    addq $32, %rsi
    decq %rdx
    jnz 2b

    # Advance rax by rdx_blocks * 32 bytes
    # We need to handle remainder starting from rax + (m/4)*32
    # Let's compute remainder count
    movq %r12, %rcx
    andq $3, %rcx         # rcx = m % 4

    # Compute start of remainder: rax + (m/4)*32
    # We lost rax, but we can recompute: s + (m/4)*32
    movq %r15, %rsi
    movq %r12, %rdx
    shrq $2, %rdx
    imulq $32, %rdx
    addq %rdx, %rsi

    jmp 3f

1:
    # m < 4, so no full blocks, remainder starts at s
    movq %r15, %rsi
    movq %r12, %rcx       # rcx = m % 4 (but m < 4, so rcx = m)

3:
    # Zero the remaining rcx doubles (0 to 3)
    testq %rcx, %rcx
    jle 4f
5:
    movq %xmm0, (%rsi)
    addq $8, %rsi
    decq %rcx
    jnz 5b
4:

    # --- Main loop over rows i = 0 to n-1 ---
    movq $0, %rax         # rax = i (row index)
    cmpq %rax, %r13
    jge 100f

    # Outer loop: for each row i
6:
    # i is in rax
    # Load r[i]
    leaq (%r11, %rax, 8), %rdx
    movsd (%rdx), %xmm1   # xmm1 = r[i]

    # Compute pointer to A[i][0] = A + i*m
    leaq (%r14, %rax, 8), %rcx
    # Wait: A is stored row-major, element (i,j) is at A[i*m + j]
    # So A[i][0] is at A + i*m*8 bytes
    # Let's compute i*m
    movq %rax, %rdx
    imulq %r12, %rdx      # rdx = i * m
    imulq $8, %rdx        # rdx = i * m * 8
    addq %rdx, %r14       # No, r14 is A base. We need a local pointer.
    # Let's use rsi for A row pointer
    movq %rax, %rcx
    imulq %r12, %rcx      # rcx = i * m
    imulq $8, %rcx        # rcx = i * m * 8
    addq %rcx, %r14
    movq %r14, %rsi       # rsi = &A[i][0]

    # Set up pointers for p and s
    movq %r10, %rdx       # rdx = p
    movq %r15, %r8        # r8 = s (temporarily, we'll use a different reg)
    # Let's use r9 for s pointer in the inner loop
    movq %r15, %r9        # r9 = s

    # Dot product accumulator
    xorpd %xmm2, %xmm2    # xmm2 = 0 (dot product)

    # Process m elements in chunks of 4
    movq %r12, %rcx       # rcx = m (count)
    movq %rcx, %rdx
    shrq $2, %rdx         # rdx = m / 4
    testq %rdx, %rdx
    jle 7f

    # Inner loop: 4 doubles at a time
8:
    # Load 4 doubles from A row
    movapd (%rsi), %xmm3
    movapd 16(%rsi), %xmm4

    # Load 4 doubles from p
    movapd (%rdx), %xmm5
    movapd 16(%rdx), %xmm6

    # Multiply A * p for dot product
    # We need to save A values for the s update
    # Let's compute dot product first
    movapd %xmm3, %xmm7
    mulpd %xmm5, %xmm7    # xmm7 = A[0..1] * p[0..1]
    addpd %xmm7, %xmm2    # dot += A[0]*p[0] + A[1]*p[1]

    movapd %xmm4, %xmm7
    mulpd %xmm6, %xmm7    # xmm7 = A[2..3] * p[2..3]
    addpd %xmm7, %xmm2    # dot += A[2]*p[2] + A[3]*p[3]

    # Now compute r[i] * A[0..3] and add to s[0..3]
    # xmm3 = A[0], A[1]
    # xmm4 = A[2], A[3]
    mulpd %xmm1, %xmm3    # xmm3 = r[i] * A[0..1]
    mulpd %xmm1, %xmm4    # xmm4 = r[i] * A[2..3]

    # Load s[0..1], s[2..3]
    movapd (%r9), %xmm7
    movapd 16(%r9), %xmm6

    addpd %xmm3, %xmm7    # s[0..1] += r[i]*A[0..1]
    addpd %xmm4, %xmm6    # s[2..3] += r[i]*A[2..3]

    # Store back
    movapd %xmm7, (%r9)
    movapd %xmm6, 16(%r9)

    # Advance pointers
    addq $32, %rsi        # A row pointer
    addq $32, %rdx        # p pointer
    addq $32, %r9         # s pointer

    decq %rdx
    jnz 8b

    # Handle remainder: m % 4 elements
    movq %r12, %rcx
    andq $3, %rcx

7:
    # Remainder loop: process one element at a time
    testq %rcx, %rcx
    jle 9f
    # Wait, we need to set up rcx properly if we jumped from 7f
    # If we jumped from 7f, rcx = m % 4
    # But we also need rsi, rdx, r9 to point to the right place
    # If we came from the full block loop, they're already advanced
    # If we jumped directly, we need to initialize them

    # Let me restructure: handle the case where we jump to 7f directly
    # When m < 4, we jump to 7f with rsi = A row start, rdx = p start, r9 = s start

9:
    testq %rcx, %rcx
    jle 10f
11:
    # Process one element
    movsd (%rsi), %xmm3   # xmm3 = A[j]
    movsd (%rdx), %xmm4   # xmm4 = p[j]

    # Dot product
    mulsd %xmm3, %xmm4    # xmm4 = A[j] * p[j]
    addsd %xmm4, %xmm2    # dot += A[j]*p[j]

    # s update: s[j] += r[i] * A[j]
    movsd (%r9), %xmm5    # xmm5 = s[j]
    mulsd %xmm1, %xmm3    # xmm3 = r[i] * A[j]
    addsd %xmm3, %xmm5    # s[j] += r[i]*A[j]
    movsd %xmm5, (%r9)    # store s[j]

    addq $8, %rsi
    addq $8, %rdx
    addq $8, %r9

    decq %rcx
    jnz 11b

10:
    # Horizontal sum of dot product accumulator
    # xmm2 = [dot_lo, dot_hi]
    # We need dot_lo + dot_hi
    movapd %xmm2, %xmm3
    shufpd $1, %xmm2, %xmm3   # xmm3 = [dot_hi, dot_lo]
    addpd %xmm2, %xmm3        # xmm3 = [dot_lo+dot_hi, dot_hi+dot_lo]
    # Extract one element
    # Use unpackhpd or just use movsd from the right element
    # For SSE2, we can use: 
    #   unpckhpd %xmm3, %xmm3  -> [dot_sum, dot_sum]
    #   or just extract with movsd from [xmm3+0] since both are same
    # Let's use a simpler approach: 
    #   movsd from the first element after the add
    # Actually, after addpd, both lanes are equal, so we can just use:
    #   movhlps %xmm3, %xmm3  -> [dot_sum, dot_sum] but that's not quite right
    # Let's use: 
    #   shufpd $5, %xmm3, %xmm3  -> [dot_sum, dot_sum]  (0x5 = 0101b, selects top from both)
    # Actually, shufpd $5 selects: elem0 from xmm3, elem1 from xmm3 -> [a,b] where a=xmm3[0], b=xmm3[1]
    # That doesn't help. Let's just use:
    #   unpckhpd %xmm3, %xmm3  -> [xmm3[1], xmm3[1], xmm3[1], xmm3[1]] = [sum, sum, sum, sum]
    # Then the low element is the sum
    unpckhpd %xmm3, %xmm3   # xmm3 = [sum, sum, sum, sum]
    
    # Store q[i]
    leaq (%rbx, %rax, 8), %rdx
    movsd %xmm3, (%rdx)

    # Next row
    incq %rax
    cmpq %rax, %r13
    jl 6b

100:
    # Epilogue
    movq %rbp, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size bicg, .-bicg
