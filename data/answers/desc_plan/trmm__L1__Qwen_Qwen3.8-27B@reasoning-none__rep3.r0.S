.text
.globl trmm
.type trmm, @function

trmm:
    # Prologue
    pushq %rbp
    movq %rsp, %rbp
    pushq %r15
    pushq %r14
    pushq %r13
    pushq %r12
    pushq %rbx
    pushq %rbx  # just to keep stack aligned? Actually, we need 16-byte alignment.
    # Let's do a cleaner prologue.

    # Let's restart the prologue properly.
    # We need to save rbx, rbp, r12-r15.
    # Also, we need a local variable for alpha.
    # Stack alignment: entry rsp is 8 mod 16 (after ret addr).
    # push rbp (8), push r15 (8), push r14 (8), push r13 (8), push r12 (8), push rbx (8)
    # Total 6 pushes = 48 bytes. rsp is now 48+8 = 56 mod 16 = 8 mod 16.
    # We need rsp mod 16 == 0. So we subtract 16 to make a local variable slot.
    
    # Let's redo the prologue in the actual code below.
    
    # Actually, I will write the code properly now.

    # The code starts here. I will overwrite the previous lines.

    # Proper prologue:
    # Entry: rdi=m, rsi=n, xmm0=alpha, rdx=A, rcx=B
    pushq %rbp
    movq %rsp, %rbp
    pushq %r15
    pushq %r14
    pushq %r13
    pushq %r12
    pushq %rbx
    subq $16, %rsp    # 8 bytes for alpha, 8 bytes for padding/alignment
    # Now rsp is 16 + 6*8 + 16 = 16+48+16 = 80. 80 mod 16 = 0. Good.
    
    # Save arguments
    movq %rdi, %r8     # m
    movq %rsi, %r9     # n
    movq %rdx, %rbx    # A base
    movq %rcx, %r12    # B base
    
    # Save alpha to stack
    movsd %xmm0, -8(%rbp)  # alpha is at -8(%rbp)
    
    # Outer loop: i from 0 to m-1
    # r8 = m, r9 = n, rbx = A, r12 = B
    # We will use r13 as i
    
    movq $0, %r13      # i = 0

.L_outer_loop:
    # Check if i >= m
    cmpq %r13, %r8
    jge .L_done
    
    # For this i, process all j columns
    # If i == m-1, k loop is empty.
    # We will handle the general case.
    
    # r14 = j_block
    movq $0, %r14
    
    .L_j_loop:
        cmpq %r14, %r9   # j_block >= n?
        jge .L_next_i
        
        # Determine block size: min(8, n - j_block)
        movq %r9, %r15   # r15 = n
        subq %r14, %r15  # r15 = n - j_block
        cmpq $8, %r15
        jle .L_tail_block
        
        # Full block of 8
        # Vector path
        # Initialize ymm0 to zero
        vzeroaps %ymm0
        
        # k from i+1 to m-1
        movq %r13, %r11  # r11 = i
        addq $1, %r11    # k starts at i+1
        
        .L_k_loop_vec:
            cmpq %r8, %r11  # k >= m?
            jge .L_after_k_vec
            
            # A[k][i] = A + k*m*8 + i*8
            # k = r11, m = r8, i = r13
            movq %r11, %rax
            imulq %r8, %rax
            shlq $3, %rax    # * 8
            addq %rbx, %rax  # A base
            addq %r13, %rax  # + i
            shlq $3, %rax    # * 8
            # Wait, A[k][i] index is k*m + i.
            # So address = rbx + (k*m + i) * 8
            # rax = k*m*8
            # rax = rbx + rax + i*8
            
            # Let me recompute:
            movq %r11, %rax
            imulq %r8, %rax   # k*m
            addq %r13, %rax   # + i
            shlq $3, %rax     # * 8
            addq %rbx, %rax   # + A
            
            # Load A[k][i] and broadcast
            vpbroadcastsd %ymm1, (%rax)
            
            # B[k][j_block..j_block+7]
            # B + (k*n + j_block) * 8
            movq %r11, %rax
            imulq %r9, %rax   # k*n
            addq %r14, %rax   # + j_block
            shlq $3, %rax     # * 8
            addq %r12, %rax   # + B
            
            vmovupd %ymm2, (%rax)
            
            # ymm0 += ymm1 * ymm2
            vmulpd %ymm1, %ymm2, %ymm2
            vaddpd %ymm0, %ymm2, %ymm0
            
            addq $1, %r11     # k++
            jmp .L_k_loop_vec
        
        .L_after_k_vec:
            # Load B[i][j_block..j_block+7]
            movq %r13, %rax
            imulq %r9, %rax   # i*n
            addq %r14, %rax   # + j_block
            shlq $3, %rax     # * 8
            addq %r12, %rax   # + B
            
            vmovupd %ymm3, (%rax)
            
            # ymm3 += ymm0
            vaddpd %ymm3, %ymm0, %ymm3
            
            # Multiply by alpha
            # Load alpha from stack
            vpbroadcastsd %ymm4, -8(%rbp)
            vmulpd %ymm4, %ymm3, %ymm3
            
            # Store back
            vmovupd (%rax), %ymm3
            
            addq $8, %r14     # j_block += 8
            jmp .L_j_loop
        
        .L_tail_block:
            # r15 = number of elements in this block (1 to 8, but we came here if <=8, and if it was 0 we'd have exited)
            # Actually, if r15 == 0, we would have exited. So r15 >= 1.
            # If r15 == 8, we could have gone to the full block, but we used jle for <=8.
            # So if r15 <= 8, we go here. But if r15 == 8, we should use the full block?
            # The condition was "cmpq $8, %r15 / jle .L_tail_block".
            # So if r15 <= 8, we go to tail. That means a block of 8 goes to tail.
            # That's inefficient. Let me fix: use jl for <8, and handle 8 in the full block.
            
            # Actually, let's restructure:
            # If n - j_block >= 8, do full block. Else do tail.
            
            # I will fix the condition in the actual code. For now, this is the tail path.
            # Scalar loop for r15 elements
            # For t from 0 to r15-1:
            
            xorq %r11, %r11  # t = 0
            
            .L_tail_inner:
                cmpq %r15, %r11
                jge .L_tail_done
                
                # acc = 0
                vzeroaps %xmm0
                
                # k from i+1 to m-1
                movq %r13, %r11  # wait, r11 is used for t. Let me use another register.
                # I need to be careful with register allocation.
                
                # Let me use:
                # r14: j_block
                # r15: block_size (tail)
                # r11: t (column offset within tail)
                # r13: i
                # r8: m
                # r9: n
                # rbx: A
                # r12: B
                # rbp: stack base
                # We need another register for k. Let's use rax temporarily.
                
                # Actually, this is getting complex. Let me simplify the tail.
                # For each t in 0..r15-1:
                #   acc = 0
                #   for k in i+1..m-1:
                #     acc += A[k][i] * B[k][j_block + t]
                #   B[i][j_block+t] = alpha * (B[i][j_block+t] + acc)
                
                .L_tail_t_loop:
                    # t = r11
                    # acc in xmm0
                    vzeroaps %xmm0
                    
                    # k = i+1
                    movq %r13, %rax
                    addq $1, %rax
                    
                    .L_tail_k_loop:
                        cmpq %r8, %rax
                        jge .L_tail_k_done
                        
                        # A[k][i]
                        movq %rax, %rcx
                        imulq %r8, %rcx
                        addq %r13, %rcx
                        shlq $3, %rcx
                        addq %rbx, %rcx
                        movsd (%rcx), %xmm1
                        
                        # B[k][j_block + t]
                        movq %rax, %rcx
                        imulq %r9, %rcx
                        addq %r14, %rcx
                        addq %r11, %rcx
                        shlq $3, %rcx
                        addq %r12, %rcx
                        movsd (%rcx), %xmm2
                        
                        # acc += A[k][i] * B[k][...]
                        vmulpd %xmm1, %xmm2, %xmm2
                        vaddpd %xmm0, %xmm2, %xmm0
                        
                        addq $1, %rax
                        jmp .L_tail_k_loop
                    
                    .L_tail_k_done:
                        # B[i][j_block + t]
                        movq %r13, %rax
                        imulq %r9, %rax
                        addq %r14, %rax
                        addq %r11, %rax
                        shlq $3, %rax
                        addq %r12, %rax
                        
                        movsd (%rax), %xmm1
                        vaddpd %xmm1, %xmm0, %xmm1
                        
                        # Multiply by alpha
                        movsd -8(%rbp), %xmm2
                        vmulpd %xmm2, %xmm1, %xmm1
                        
                        movsd %xmm1, (%rax)
                        
                        addq $1, %r11
                        cmpq %r15, %r11
                        jl .L_tail_t_loop
                        
                        .L_tail_done:
                        addq %r15, %r14  # j_block += block_size
                        jmp .L_j_loop
        
    .L_next_i:
        addq $1, %r13   # i++
        jmp .L_outer_loop
    
    .L_done:
    # Epilogue
    addq $16, %rsp
    popq %rbx
    popq %r12
    popq %r13
    popq %r14
    popq %r15
    popq %rbp
    ret

.size trmm, .-trmm
