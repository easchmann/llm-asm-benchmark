	.text
	.globl atax
	.type atax, @function

atax:
    # Save callee-saved registers
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $16, %rsp

    # Input registers (System V AMD64 ABI):
    # rdi = m
    # rsi = n
    # rdx = A
    # rcx = x
    # r8  = y
    # r9  = tmp

    # Set up local registers
    movq    %rsi, %r15        # r15 = n
    movq    %r9,  %r14        # r14 = tmp base pointer
    movq    %r8,  %r13        # r13 = y base pointer
    movq    %rcx, %r12        # r12 = x base pointer
    movq    %rdx, %rbx        # rbx = A pointer (will walk through rows)

    # --- Step 1: Zero out y[0..n-1] ---
    movq    %r13, %rcx        # rcx = current write pointer into y
    movq    %r15, %rax        # rax = n
    shrq    $2, %rax          # rax = n / 4

    # Create zero ymm register
    vpxor   %ymm0, %ymm0, %ymm0

.zero_y_vec:
    testq   %rax, %rax
    jle     .zero_y_scalar
    vmovupd %ymm0, (%rcx)
    addq    $32, %rcx
    decq    %rax
    jmp     .zero_y_vec

.zero_y_scalar:
    movq    %r15, %rax        # rax = n
    andq    $3, %rax          # rax = n % 4
.zero_y_scalar_loop:
    testq   %rax, %rax
    jle     .zero_y_done
    movsd   %xmm0, (%rcx)     # store 0.0 (xmm0 low 64 bits is 0)
    addq    $8, %rcx
    decq    %rax
    jmp     .zero_y_scalar_loop

.zero_y_done:
    vzeroupper

    # --- Main outer loop over rows i = 0 to m-1 ---
    # Use r11 as the loop counter (caller-saved, safe to use)
    xorq    %r11, %r11        # i = 0

.outer_loop:
    cmpq    %rdi, %r11        # compare i with m
    jge     .done

    # Save the start of current row A[i]
    movq    %rbx, %r10

    # --- Inner loop 1: Compute dot product tmp[i] = sum_j A[i][j] * x[j] ---
    movq    %r12, %rcx        # rcx = x pointer (reset to base each iteration)
    vpxor   %ymm0, %ymm0, %ymm0  # ymm0 = accumulator

    movq    %r15, %rax        # rax = n
    shrq    $2, %rax          # rax = n / 4

.dot_prod_vec:
    testq   %rax, %rax
    jle     .dot_prod_scalar
    vmulpd  (%rcx), %ymm1, %ymm1   # ymm1 = A[i][j..j+3] * x[j..j+3]
    vaddpd  %ymm1, %ymm0, %ymm0   # ymm0 += ymm1
    addq    $32, %rbx
    addq    $32, %rcx
    decq    %rax
    jmp     .dot_prod_vec

.dot_prod_scalar:
    movq    %r15, %rax        # rax = n
    andq    $3, %rax          # rax = n % 4
.dot_prod_scalar_loop:
    testq   %rax, %rax
    jle     .dot_prod_reduce
    movsd   (%rbx), %xmm1
    mulsd   (%rcx), %xmm1
    addsd   %xmm1, %xmm0
    addq    $8, %rbx
    addq    $8, %rcx
    decq    %rax
    jmp     .dot_prod_scalar_loop

.dot_prod_reduce:
    # Reduce ymm0 = [s0, s1, s2, s3] to a single scalar sum
    # xmm0 contains [s0, s1] (low 128 bits of ymm0)
    # We need to add s2 and s3 (in high 128 bits)
    # Get s2+s3 by adding the top two elements
    movhlps %xmm0, %xmm2     # xmm2 = [s3, s2] (this swaps to get high part)
    # Actually, let's do this more carefully
    # ymm0 = [s0, s1, s2, s3]
    # xmm0 (low) = [s0, s1]
    # We need to add s2 and s3
    # Use movhpd to get [s2, s3] into xmm2
    movhpd  %ymm0, %xmm2     # xmm2 = [s2, s3]
    addpd   %xmm2, %xmm0     # xmm0 = [s0+s2, s1+s3]
    # Now add the two doubles in xmm0
    unpckhpd %xmm0, %xmm0    # xmm0 = [s1+s3, s1+s3, s1+s3, s1+s3]
    addsd   %xmm0, %xmm0     # xmm0 low = (s0+s2) + (s1+s3) = total sum
    # Wait, unpckhpd duplicates the high elements. Let me fix this.
    # Better approach:
    # After addpd, xmm0 = [s0+s2, s1+s3]
    # Use shufpd or just add the two elements
    movsd   %xmm0, %xmm2     # xmm2 = [s0+s2, ...]
    movhpd  %xmm0, %xmm2     # No, this overwrites. Let me redo.
    # Simpler: after addpd %xmm2, %xmm0, we have [a, b] where a=s0+s2, b=s1+s3
    # Add a and b:
    unpcklpd %xmm0, %xmm0    # [a, b, a, b]
    # This is getting complicated. Let's use a cleaner reduction.
    # Actually, the standard way:
    # xmm0 after addpd = [s0+s2, s1+s3]
    # We want (s0+s2) + (s1+s3)
    # Use: movhlps xmm0, xmm1; addsd xmm1, xmm0
    # But we used xmm2 already. Let's just reload.

    # Let me redo the reduction properly
    # ymm0 has [s0, s1, s2, s3]
    # Load low 128 into xmm1
    movlpd  %ymm0, %xmm1     # xmm1 = [s0, s1]
    # Load high 128 into xmm2
    movhpd  %ymm0, %xmm2     # xmm2 = [s2, s3]
    # Add
    addpd   %xmm2, %xmm1     # xmm1 = [s0+s2, s1+s3]
    # Now sum the two elements of xmm1
    movhlps %xmm1, %xmm2     # xmm2 = [s1+s3, s1+s3]
    addsd   %xmm2, %xmm1     # xmm1 low = (s0+s2) + (s1+s3)

    vzeroupper
    movsd   %xmm1, (%r14)     # Store tmp[i]
    addq    $8, %r14          # Advance tmp pointer to next slot
    movq    %r10, %rbx        # Reset rbx to start of row A[i] for second inner loop

    # --- Inner loop 2: y[j] += A[i][j] * tmp[i] ---
    # Load tmp[i] (just stored) and broadcast
    movsd   -8(%r14), %xmm5   # Load the value we just stored
    vbroadcastsd %xmm5, %ymm5 # ymm5 = [tmp[i], tmp[i], tmp[i], tmp[i]]

    movq    %r13, %rcx        # rcx = y pointer (reset to base)

    movq    %r15, %rax        # rax = n
    shrq    $2, %rax          # rax = n / 4

.update_y_vec:
    testq   %rax, %rax
    jle     .update_y_scalar
    vmulpd  %ymm5, (%rbx), %ymm1  # ymm1 = A[i][j..j+3] * tmp[i]
    vaddpd  (%rcx), %ymm1, %ymm2  # ymm2 = y[j..j+3] + ymm1
    vmovupd %ymm2, (%rcx)         # y[j..j+3] = ymm2
    addq    $32, %rbx
    addq    $32, %rcx
    decq    %rax
    jmp     .update_y_vec

.update_y_scalar:
    movq    %r15, %rax        # rax = n
    andq    $3, %rax          # rax = n % 4
.update_y_scalar_loop:
    testq   %rax, %rax
    jle     .update_y_done
    movsd   (%rbx), %xmm1
    mulsd   %xmm5, %xmm1
    addsd   %xmm1, (%rcx)
    addq    $8, %rbx
    addq    $8, %rcx
    decq    %rax
    jmp     .update_y_scalar_loop

.update_y_done:
    vzeroupper

    # Advance to next row
    # rbx should now be at A[i] + n*8, which is A[i+1][0]
    # Since we already advanced rbx through the full row in inner loop 2,
    # rbx is now at the start of the next row. But let's be safe and compute:
    # Actually, rbx was reset to r10 (start of row i) before inner loop 2,
    # and inner loop 2 advanced it by n*8 total. So rbx is now at row i+1.
    # No extra adjustment needed.

    incq    %r11              # i++
    jmp     .outer_loop

.done:
    # Restore registers
    addq    $16, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

	.size atax, .-atax
	.section .note.GNU-stack,"",@progbits
