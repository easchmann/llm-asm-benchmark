    .text
    .globl jacobi2d
    .type jacobi2d, @function

    .section .rodata
    .align 8
Lc_02:
    .double 0.2

    .section .text
jacobi2d:
    pushq %rbx
    pushq %r12
    pushq %r13

    # Load 0.2 into ymm15
    vzeroupper
    vmovsd Lc_02(%rip), %xmm15
    vbroadcastsd %xmm15, %ymm15

    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    # Total half-steps = 2 * tsteps
    imull $2, %edi
    movq %rdi, %r13        # r13 = half-step counter

    .Louter_loop:
        # Set up row pointers for this half-step
        # rdx = source pointer, rcx = destination pointer
        # For row i=1:
        #   src_row_im1 = rdx (row 0)
        #   src_row_i   = rdx + 8*n (row 1)
        #   src_row_ip1 = rdx + 16*n (row 2)
        #   dst_row_i   = rcx + 8*n (row 1)
        
        movq %rsi, %rax
        imulq $8, %rax     # rax = 8*n
        movq %rdx, %rbx    # rbx = src row i-1 (row 0)
        leaq (%rdx,%rax), %r10   # r10 = src row i (row 1)
        leaq (%r10,%rax), %r12   # r12 = src row i+1 (row 2)
        leaq (%rcx,%rax), %r11   # r11 = dst row i (row 1)
        
        movq $1, %r8       # r8 = row index i = 1

        # Compute end of vector part: 1 + ((n-2) & -4)
        movq %rsi, %rax
        decq %rax          # n-1
        decq %rax          # n-2
        andq $-4, %rax     # (n-2) & -4
        incq %rax          # 1 + ((n-2) & -4)
        movq %rax, %rax    # rax = vec_end

        .Lrow_loop:
            # Vector part: j from 1 while j < vec_end, step 4
            movq $1, %r9
            movq %r13, %r14  # save half-step counter? No, we don't need to. Let me use rax for vec_end
            
            # Wait, I overwrote r13. Let me fix: r13 was the half-step counter.
            # I need a separate register for vec_end. Let me use r14.
            # But r14 is caller-saved, which is fine.
            
            # Recompute vec_end
            movq %rsi, %rax
            decq %rax
            decq %rax
            andq $-4, %rax
            incq %rax
            movq %rax, %r14  # r14 = vec_end

            .Lvec_loop:
                # Load and compute 4 doubles at once
                # offset = 8*j
                movq %r9, %rax
                imulq $8, %rax
                
                # Load centre, left, right from row i
                vmovupd (%r10,%rax), %ymm0
                vmovupd -8(%r10,%rax), %ymm1
                vmovupd 8(%r10,%rax), %ymm2
                
                # Add: centre + left + right
                vaddpd %ymm1, %ymm0, %ymm0
                vaddpd %ymm2, %ymm0, %ymm0
                
                # Load and add row i+1
                vmovupd (%r12,%rax), %ymm1
                vaddpd %ymm1, %ymm0, %ymm0
                
                # Load and add row i-1
                vmovupd (%rbx,%rax), %ymm1
                vaddpd %ymm1, %ymm0, %ymm0
                
                # Multiply by 0.2
                vmulpd %ymm15, %ymm0, %ymm0
                
                # Store to destination
                vmovupd %ymm0, (%r11,%rax)
                
                addq $4, %r9
                cmpq %r14, %r9
                jl .Lvec_loop

            # Scalar part: j from r9 while j < n-1
            .Lscal_loop:
                movq %rsi, %rax
                decq %rax       # n-1
                cmpq %r9, %rax
                jge .Lscal_done
                
                movq %r9, %rax
                imulq $8, %rax
                
                # Load centre, left, right, below, above
                vmovsd (%r10,%rax), %xmm0
                vmovsd -8(%r10,%rax), %xmm1
                vmovsd 8(%r10,%rax), %xmm2
                vmovsd (%r12,%rax), %xmm3
                vmovsd (%rbx,%rax), %xmm4
                
                # Sum
                addsd %xmm1, %xmm0
                addsd %xmm2, %xmm0
                addsd %xmm3, %xmm0
                addsd %xmm4, %xmm0
                
                # Multiply by 0.2
                mulsd Lc_02(%rip), %xmm0
                
                # Store
                vmovsd %xmm0, (%r11,%rax)
                
                incq %r9
                jmp .Lscal_loop
            .Lscal_done:

            # Advance to next row
            movq %rsi, %rax
            imulq $8, %rax    # 8*n
            addq %rax, %rbx
            addq %rax, %r10
            addq %rax, %r12
            addq %rax, %r11
            
            incq %r8
            movq %rsi, %rax
            decq %rax         # n-1
            cmpq %r8, %rax
            jl .Lrow_loop
        
        # End of row loop for this half-step
        
        # Swap source and destination
        xchgq %rdx, %rcx
        
        # Decrement half-step counter
        decq %r13
        jne .Louter_loop

    vzeroupper
    popq %r13
    popq %r12
    popq %rbx
    ret
    .size jacobi2d, .-jacobi2d
