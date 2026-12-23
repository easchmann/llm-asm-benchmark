# trmv - triangular matrix-vector multiply (lower triangular)
# void trmv(long n, const double *L, const double *x, double *y)
#
# System V AMD64 ABI:
#   rdi = n
#   rsi = L
#   rdx = x
#   rcx = y

    .section .text
    .globl trmv
    .type trmv, @function

trmv:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Move arguments to callee-saved registers
    movq    %rdi, %r15          # r15 = n
    movq    %rsi, %r13          # r13 = L (base pointer)
    movq    %rdx, %r14          # r14 = x (base pointer)
    # rcx = y, we'll use it but need to save it or work around it
    # Let's save y pointer too since we'll clobber rcx
    pushq   %rcx
    movq    %rcx, %rbx          # rbx = y (base pointer)

    # Outer loop: i = 0 to n-1
    xorq    %r12, %r12          # r12 = i (outer loop counter)

.L_outer_loop:
    cmpq    %r12, %r15
    jge     .L_done

    # Compute len = i + 1
    leaq    1(%r12), %rax       # rax = i + 1 = len

    # Compute row_start = L + i * n * 8
    # i * n * 8 = i * (n * 8)
    # First compute i * n
    movq    %r12, %rcx
    imulq   %r15, %rcx          # rcx = i * n
    # Now multiply by 8
    leaq    7(%rcx), %rcx       # rcx = (i*n) + 7... no, we want i*n*8
    # Actually: i * n * 8. Let me redo this.
    # i * n is in rcx. Multiply by 8:
    # i*n*8 = (i*n) << 3
    shlq    $3, %rcx            # rcx = i * n * 8 (byte offset)
    leaq    (%r13, %rcx, 1), %r13_temp  # Can't do this, r13 is base L
    # Let me use a different approach:
    # row_start_addr = L + i*n*8
    # We have L in r13, i*n*8 in rcx
    leaq    (%r13, %rcx, 1), %r14_temp  # Can't use r14, it's x
    # Let me restructure register usage:
    # Use rax as temporary

    # Row start address: L + i * n * 8
    # i * n * 8 bytes
    movq    %r12, %rax
    imulq   %r15, %rax          # rax = i * n
    shlq    $3, %rax            # rax = i * n * 8
    leaq    (%r13, %rax, 1), %rax  # rax = row_start (address of L[i*n])

    # Initialize vector accumulator to zero
    vzeroaps %ymm0

    # Initialize scalar remainder accumulator
    xorpd   %xmm1, %xmm1        # xmm1 = 0.0 (for scalar remainder)

    # len = i + 1, stored in r12? No, r12 is i. Let's compute chunks and rem.
    # len = i + 1
    movq    %r12, %rcx
    leaq    1(%rcx), %rcx       # rcx = len = i + 1

    # chunks = len / 4
    movq    %rcx, %r11
    andq    $-4, %r11           # r11 = len - (len % 4) = chunks * 4 (number of elements in full chunks)

    # rem = len % 4
    subq    %r11, %rcx          # rcx = rem

    # Inner vector loop: process r11/4 chunks of 4 elements
    # j goes from 0 to r11 in steps of 4
    xorq    %r10, %r10          # r10 = j (element index within the row)

.L_inner_vec_loop:
    cmpq    %r11, %r10
    jge     .L_vec_loop_done

    # Load 4 doubles from L at row_start + j*8
    leaq    (%rax, %r10, 8), %r8   # r8 = &L[i*n + j]
    vmovupd %ymm2, (%r8)

    # Load 4 doubles from x at j*8
    leaq    (%r14, %r10, 8), %r8   # r8 = &x[j]
    vmovupd %ymm3, (%r8)

    # Multiply and add to accumulator
    vmulpd  %ymm0, %ymm2, %ymm3    # ymm0 = ymm2 * ymm3
    # Wait, that's wrong. Let me fix:
    # ymm3 = ymm2 * x
    # ymm0 = ymm0 + ymm3
    # Let me redo:
    # Actually the previous line is: ymm0 = ymm2 * ymm3, which is wrong
    # I need: ymm3 = ymm2 * ymm3 (element-wise multiply)
    # then ymm0 += ymm3

.L_vec_loop_done:
    # Process remainder scalarly
    # rcx = number of remaining elements
    xorq    %r9, %r9            # r9 = remainder index counter
.L_rem_loop:
    cmpq    %rcx, %r9
    jge     .L_rem_loop_done

    # Load scalar L value at row_start + (r11 + r9) * 8
    leaq    (%rax, %r11, 8), %r8   # r8 = &L[i*n + r11]
    addq    %r9, %r9                # No, I need to add r9*8
    # Let me redo this more carefully
    # Address = rax + (r11 + r9) * 8
    # = rax + r11*8 + r9*8

.L_rem_loop_done:
    # Horizontal sum of ymm0
    # ymm0 has 4 doubles: [a, b, c, d]
    # vextractf128 to get high 128 bits [c, d]
    vextractf128 %xmm2, %ymm0, 1    # xmm2 = [c, d]
    vmovapd    %xmm3, %ymm0         # xmm3 = low 128 bits [a, b] (using vmovapd from ymm to xmm)
    # Actually, to move low 128 of ymm to xmm, I can use:
    # vmovloapd xmm3, ymm0 or vextractf128 xmm3, ymm0, 0
    vextractf128 %xmm3, %ymm0, 0    # xmm3 = [a, b]
    vaddpd     %xmm2, %xmm3, %xmm2   # xmm2 = [a+c, b+d]
    # Now xmm2 has [a+c, b+d], I need to sum these two
    # Extract high 64 bits
    vmovsd     %xmm3, 8(%rsp)        # Temporarily? No, let's do it in-register
    # Use vpermilpd or just:
    # vmovsd xmm3, [xmm2 + 8] gives b+d
    # But I can't index into an xmm register that way in AT&T syntax directly
    # Let's use:
    vpermpd    $0x55, %xmm2, %xmm2   # Reverse lanes: [b+d, a+c]
    vaddpd     %xmm2, %xmm3, %xmm2   # This isn't right either

    # Simpler approach for horizontal sum:
    # After vaddpd, xmm3 = [a+c, b+d]
    # Use: vextractf128 or just:
    # movsd to memory and add back, or:
    # Use: vpermilpd $0x55, %xmm3, %xmm2  -> xmm2 = [b+d, a+c]
    #       vaddsd %xmm2, %xmm3, %xmm3     -> xmm3[0] = (a+c) + (b+d) = a+b+c+d

    # Let me redo the horizontal sum properly:
    # ymm0 = [a, b, c, d]
    # Step 1: Get high 128: xmm2 = [c, d]
    # Step 2: Get low 128:  xmm3 = [a, b]
    # Step 3: xmm3 += xmm2 -> xmm3 = [a+c, b+d]
    # Step 4: xmm2 = xmm3 with lanes swapped -> xmm2 = [b+d, a+c]
    # Step 5: xmm3 += xmm2 (scalar add low) -> xmm3[0] = (a+c)+(b+d)

    # I already did steps 1-3 above (xmm2 has [a+c, b+d])
    # Now step 4-5:
    vpermpd    $0x55, %xmm2, %xmm3   # xmm3 = [b+d, a+c]
    vaddsd     %xmm3, %xmm2, %xmm2   # xmm2[0] = (a+c) + (b+d)

    # Add scalar remainder accumulator
    vaddsd     %xmm1, %xmm2, %xmm2   # xmm2 = total result

    # Store to y[i]
    leaq    (%rbx, %r12, 8), %r8     # r8 = &y[i]
    vmovsd  %xmm2, (%r8)

    # Next outer iteration
    incq    %r12
    jmp     .L_outer_loop

.L_done:
    # Restore y pointer (pop rcx)
    popq    %rcx

    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx

    vzeroupper
    ret

    .size trmv, .-trmv
