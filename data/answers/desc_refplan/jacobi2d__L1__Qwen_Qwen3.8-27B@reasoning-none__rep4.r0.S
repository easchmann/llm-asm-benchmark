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

    # Load 0.2 into ymm15
    vmovsd Lc_02(%rip), %xmm15
    vbroadcastsd %xmm15, %ymm15

    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    # Convert tsteps to half-steps: each tstep is two half-steps
    # Actually, re-reading the problem:
    # repeat tsteps times:
    #     for each interior point: B <- 0.2*(A neighbors)
    #     for each interior point: A <- 0.2*(B neighbors)
    # So we need tsteps iterations of this two-step process.
    # Each iteration consists of two "half-steps": A->B then B->A.
    # So total half-steps = 2 * tsteps.
    
    # Let's use:
    # rdi = tsteps (loop counter for full steps)
    # We'll do tsteps iterations, each with two phases
    
    # Actually, let me re-think. The plan says rdi becomes 2*tsteps half-steps.
    # Let's follow that.
    
    imull $2, %edi
    movq %rdi, %rax        # rax = 2*tsteps (half-step counter)
    
    # rdx = A (source), rcx = B (dest) for the first half-step
    # In first half-step: A -> B, so source=A, dest=B
    # In second half-step: B -> A, so source=B, dest=A
    
    .Louter_loop:
        # Set up row pointers for this half-step
        # rdx = source pointer, rcx = destination pointer
        # For row i=1:
        #   src_row_i = rdx + 8*n   (row 1)
        #   src_row_im1 = rdx        (row 0)
        #   src_row_ip1 = rdx + 16*n (row 2)
        #   dst_row_i = rcx + 8*n    (row 1)
        
        movq %rdx, %r10    # will point to source row i
        movq %rdx, %rbx    # will point to source row i-1
        leaq 8(%rdx), %r12 # temporarily, will adjust
        # Actually, let's compute properly:
        # n is in rsi
        # row i-1 = rdx + 8*(i-1)*n
        # row i   = rdx + 8*i*n  
        # row i+1 = rdx + 8*(i+1)*n
        
        # For i=1:
        # row 0 = rdx
        # row 1 = rdx + 8*n
        # row 2 = rdx + 16*n
        
        movq %rdx, %rbx    # rbx = src row i-1 (row 0 when i=1)
        leaq 8(%rdx), %r10
        # r10 = rdx + 8*n? No, need 8*n bytes
        # Let me compute: offset = 8 * n
        movq %rsi, %rax
        imulq $8, %rax      # rax = 8*n
        leaq (%rdx,%rax), %r10   # r10 = rdx + 8*n = src row 1
        leaq 16(%rdx), %r12
        # Need rdx + 16*n
        movq %rsi, %rax
        imulq $16, %rax     # rax = 16*n
        leaq (%rdx,%rax), %r12   # r12 = rdx + 16*n = src row 2
        
        leaq 8(%rcx), %r11
        # Need rcx + 8*n
        movq %rsi, %rax
        imulq $8, %rax      # rax = 8*n
        leaq (%rcx,%rax), %r11   # r11 = rcx + 8*n = dst row 1
        
        # r8 = row index i, starting at 1
        movq $1, %r8
        # End condition for rows: i < n-1, i.e., i <= n-2
        # We'll use: continue while r8 < n-1
        
        # For each row:
        .Lrow_loop:
            # Vector part: j from 1 while j < 1 + ((n-2) & -4)
            # Interior columns: 1 to n-2 (inclusive)
            # Vector part handles j=1,5,9,... up to where we have at least 4 consecutive interior cols
            # The plan says: rax = 1 + ((n-2) & -4)
            # This is the end (exclusive) for the vector loop over j, stepping by 4
            
            movq %rsi, %rax
            decq %rax       # n-1
            decq %rax       # n-2
            andq $-4, %rax  # (n-2) & -4
            incq %rax       # 1 + ((n-2) & -4)
            movq %rax, %r13 # save end of vector part
            
            # j starts at 1
            movq $1, %r9
            .Lvec_loop:
                # Load and compute: B[i][j..j+3] = 0.2 * (A[i][j..j+3] + A[i][j-1..j+2] + A[i][j+1..j+4] + A[i+1][j..j+3] + A[i-1][j..j+3])
                
                # r10 = src row i, rbx = src row i-1, r12 = src row i+1, r11 = dst row i
                # r9 = j (current column, multiple of 4 offset from 1? No, j=1,5,9,...)
                
                # Offsets from base row pointer:
                # centre: 8*j
                # left: 8*(j-1) = 8*j - 8
                # right: 8*(j+1) = 8*j + 8
                # row above: 8*j
                # row below: 8*j
                
                # Compute offset = 8*j
                movq %r9, %rax
                imulq $8, %rax
        
                # Load centre row
                vmovup_pd (%r10,%rax), %ymm0
                # Load left: 8*j - 8
                vmovup_pd -8(%r10,%rax), %ymm1
                # Load right: 8*j + 8
                vmovup_pd 8(%r10,%rax), %ymm2
                
                # Add: centre + left
                vaddpd %ymm1, %ymm0, %ymm0
                # Add right
                vaddpd %ymm2, %ymm0, %ymm0
                # Load and add row below (i+1)
                vmovup_pd (%r12,%rax), %ymm1
                vaddpd %ymm1, %ymm0, %ymm0
                # Load and add row above (i-1)
                vmovup_pd (%rbx,%rax), %ymm1
                vaddpd %ymm1, %ymm0, %ymm0
                
                # Multiply by 0.2
                vmulpd %ymm15, %ymm0, %ymm0
                
                # Store to destination
                vmovup_pd %ymm0, (%r11,%rax)
                
                addq $4, %r9
                cmpq %r13, %r9
                jne .Lvec_loop
            
            # Scalar part: j from r9 while j < n-1
            # r9 currently at the end of vector part, or at 1 if vector part didn't run
            # Interior columns go up to n-2, so j < n-1 means j <= n-2
            .Lscal_loop:
                # Check if j < n-1
                movq %rsi, %rax
                decq %rax       # n-1
                cmpq %r9, %rax
                jge .Lscal_done
                
                # Load and compute scalar
                # r10 = src row i, rbx = src row i-1, r12 = src row i+1, r11 = dst row i
                # r9 = j
                movq %r9, %rax
                imulq $8, %rax
                
                # Load centre
                vmovsd (%r10,%rax), %xmm0
                # Load left
                vmovsd -8(%r10,%rax), %xmm1
                # Load right
                vmovsd 8(%r10,%rax), %xmm2
                # Load below
                vmovsd (%r12,%rax), %xmm3
                # Load above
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
            addq %r10, %r10   # wrong, need to add 8*n
            # Let me fix: advance all pointers by 8*n
            movq %rsi, %rax
            imulq $8, %rax    # 8*n
            addq %rax, %rbx
            addq %rax, %r10
            addq %rax, %r12
            addq %rax, %r11
            
            incq %r8
            # Check if r8 < n-1
            movq %rsi, %rax
            decq %rax         # n-1
            cmpq %r8, %rax
            jl .Lrow_loop
        
        # End of row loop for this half-step
        
        # Swap source and destination
        xchgq %rdx, %rcx
        
        # Decrement half-step counter
        decq %rax
        jne .Louter_loop
    
    vzeroupper
    popq %r12
    popq %rbx
    ret
    .size jacobi2d, .-jacobi2d
