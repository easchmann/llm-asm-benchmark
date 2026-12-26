    .section .text
    .globl gemm
    .type gemm, @function
    .align 16

gemm:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    
    # Arguments
    # %rdi = ni
    # %rsi = nj
    # %rdx = nk
    # %rcx = &alpha
    # %r8  = &beta
    # %r9  = C
    # [rsp+48] = A
    # [rsp+56] = B
    
    movq    48(%rsp), %r12  # r12 = A
    movq    56(%rsp), %r13  # r13 = B
    
    movq    %rdi, %r15      # r15 = ni
    movq    %rdx, %rbx      # rbx = nk
    movq    %r9,  %r14      # r14 = C
    # %rsi = nj
    
    # Precompute strides
    # B_stride = nj * 8
    movq    %rsi, %rax
    imulq   $8, %rax
    movq    %rax, %r11      # r11 = B_stride (nj*8)
    
    # Load scalars
    movsd   0(%rcx), %xmm0  # alpha
    movsd   0(%r8),  %xmm1  # beta
    vbroadcastsd %xmm0, %ymm2  # ymm2 = alpha
    vbroadcastsd %xmm1, %ymm3  # ymm3 = beta
    vzeroupper
    
    # i = 0
    xorl    %r10d, %r10d

loop_i:
    cmpq    %r15, %r10
    jge     end_i
    
    # A_row = A + i * nk * 8
    movq    %r10, %rax
    imulq   %rbx, %rax
    shlq    $3, %rax
    addq    %r12, %rax      # rax = A_row_ptr
    
    # C_row = C + i * nj * 8
    # C_row = C + i * (B_stride)
    movq    %r10, %rcx
    imulq   %r11, %rcx
    addq    %r14, %rcx      # rcx = C_row_ptr
    
    # j_vec = 0
    xorl    %r8d, %r8d

vec_j_loop:
    lea     4(%r8), %rax
    cmpq    %rsi, %rax
    jg      end_vec_j
    
    # A_ptr = A_row_ptr
    movq    %rax, %rdx      # Wait, rax was j_vec+4. 
    # Recalculate A_row_ptr? 
    # We have it in... we overwrote it?
    # Let's save A_row_ptr in r11? No, r11 is stride.
    # Let's save A_row_ptr in rax at the start of vec_j_loop.
    # But we need j_vec+4 for the check.
    # Let's use a different register for the check.
    
    # Let's restructure:
    # Check: if (j_vec + 4 > nj) break
    # Use rcx for check?
    
    lea     4(%r8), %rcx
    cmpq    %rsi, %rcx
    jg      end_vec_j
    
    # A_ptr = A + i * nk * 8
    movq    %r10, %rax
    imulq   %rbx, %rax
    shlq    $3, %rax
    addq    %r12, %rax      # rax = A_ptr
    
    # B_ptr = B + j_vec * 8
    movq    %r8, %rcx
    shlq    $3, %rcx
    addq    %r13, %rcx      # rcx = B_ptr
    
    # C_col_ptr = C_row + j_vec * 8
    # C_row is in... we need it. 
    # Let's recalculate C_row or save it.
    # Let's save C_row in r11? No, r11 is stride.
    # Let's use r11 for C_row and recalculate stride?
    # Or just recalculate C_row. It's cheap.
    
    movq    %r10, %rax
    imulq   %r11, %rax      # rax = i * nj * 8
    addq    %r14, %rax      # rax = C_row
    movq    %r8, %rcx
    shlq    $3, %rcx
    addq    %rax, %rcx      # rcx = C_col_ptr
    # But we need rcx for B_ptr? No, we used rcx for B_ptr.
    # Let's use r9 for C_col_ptr.
    
    # Recalculate C_col_ptr in r9
    movq    %r10, %rax
    imulq   %r11, %rax
    addq    %r14, %rax      # rax = C_row
    movq    %r8, %r9
    shlq    $3, %r9
    addq    %rax, %r9       # r9 = C_col_ptr
    
    # k = 0
    xorl    %r13d, %r13d    # Wait, r13 is B!
    # Use r12? r12 is A!
    # Use rbp? Callee saved.
    # Use r14? r14 is C!
    # Use r15? r15 is ni!
    # Use rbx? rbx is nk!
    # Use rsi? rsi is nj!
    # Use rdi? Caller saved, but rdi is ni? No, rdi was ni, but we moved it to r15.
    # So rdi is free!
    xorl    %rdi, %rdi      # rdi = k = 0
    
    # Accumulator ymm0 = 0
    vpxor   %ymm0, %ymm0, %ymm0
    
    # k loop
    testq   %rbx, %rbx
    je      end_k_vec
    
k_loop_vec:
    vmovsd  (%rdx), %xmm1   # xmm1 = A[i][k]
    vbroadcastsd %xmm1, %ymm1  # ymm1 = A
    vmovupd %ymm2, (%rcx)   # ymm2 = B[k][j..j+3]
    vmulpd  %ymm4, %ymm1, %ymm2
    vaddpd  %ymm0, %ymm0, %ymm4  # Wait, ymm4 is not initialized.
    # I should use ymm5 for product, ymm0 for acc.
    # Let's use:
    # vmulpd %ymm5, %ymm1, %ymm2
    # vaddpd %ymm0, %ymm0, %ymm5
    
    # Corrected:
    vmulpd  %ymm5, %ymm1, %ymm2  # ymm5 = A * B
    vaddpd  %ymm0, %ymm0, %ymm5  # ymm0 += ymm5
    
    addq    $8, %rdx          # A_ptr += 8
    addq    %r11, %rcx        # B_ptr += nj * 8
    incq    %rdi              # k++
    cmpq    %rbx, %rdi
    jl      k_loop_vec
    
end_k_vec:
    # Update C
    vmovupd %ymm1, (%r9)     # ymm1 = C[i][j..j+3]
    vmulpd  %ymm2, %ymm3, %ymm1  # ymm2 = beta * C
    vmulpd  %ymm3, %ymm2, %ymm0  # ymm3 = alpha * acc
    vaddpd  %ymm4, %ymm2, %ymm3  # ymm4 = beta*C + alpha*acc
    vmovupd %ymm4, (%r9)     # Store C
    
    # Next j_vec
    addq    $4, %r8
    jmp     vec_j_loop

end_vec_j:
    # Scalar remainder
    # r8 holds the last vector j index + 4? No, r8 is the current j_vec.
    # If we exited vec_j_loop, it means j_vec + 4 > nj.
    # So the remaining columns are from r8 to nj-1.
    # Wait, if nj=5, j_vec=0, 0+4=4 <= 5, process 0-3.
    # Then j_vec=4. 4+4=8 > 5. Exit.
    # So remaining is j=4. r8=4.
    # If nj=3, j_vec=0, 0+4=4 > 3. Exit.
    # Remaining is j=0,1,2. r8=0.
    
    # So we loop j from r8 to nj-1.
    
    cmpq    %r8, %rsi
    jge     end_i_increment  # No remainder
    
    # j = r8
    movq    %r8, %rax       # rax = j
    
scalar_j_loop:
    cmpq    %rsi, %rax
    jge     end_i_increment
    
    # A_ptr = A_row
    movq    %r10, %rcx
    imulq   %rbx, %rcx
    shlq    $3, %rcx
    addq    %r12, %rcx      # rcx = A_ptr
    
    # B_ptr = B + j * 8
    movq    %rax, %rdx
    shlq    $3, %rdx
    addq    %r13, %rdx      # rdx = B_ptr
    
    # C_col_ptr = C_row + j * 8
    movq    %r10, %rax2
    imulq   %r11, %rax2
    addq    %r14, %rax2     # rax2 = C_row
    movq    %rax, %rax3
    shlq    $3, %rax3
    addq    %rax2, %rax3    # rax3 = C_col_ptr
    # I don't have rax2, rax3. Let's use different registers.
    
    # Recalculate C_col_ptr in r9
    movq    %r10, %rax
    imulq   %r11, %rax
    addq    %r14, %rax      # rax = C_row
    movq    %r8, %rcx       # r8 is j? No, rax is j.
    # Let's use rax for j, and calculate C_col_ptr.
    
    # j is in rax.
    movq    %rax, %rcx
    shlq    $3, %rcx
    addq    %rax, %rcx      # Wait, rax was C_row. 
    # Let's save C_row in r11? No.
    # Let's just recalculate.
    
    # A_ptr in rcx? No, we need A_ptr, B_ptr, C_ptr.
    # A_ptr: 
    movq    %r10, %rax
    imulq   %rbx, %rax
    shlq    $3, %rax
    addq    %r12, %rax      # rax = A_ptr
    
    # B_ptr:
    movq    %r8, %rcx       # r8 is j? No, rax is j.
    # Let's put j in r8 again.
    movq    %r8, %rcx
    shlq    $3, %rcx
    addq    %r13, %rcx      # rcx = B_ptr
    
    # C_ptr:
    movq    %r10, %rax
    imulq   %r11, %rax
    addq    %r14, %rax      # rax = C_row
    movq    %r8, %rbp       # rbp is j
    shlq    $3, %rbp
    addq    %rax, %rbp      # rbp = C_ptr
    
    # k = 0
    xorl    %rdi, %rdi      # rdi = k
    # Accumulator xmm0 = 0
    vxorpd  %xmm0, %xmm0, %xmm0
    
    testq   %rbx, %rbx
    je      end_k_scalar
    
k_loop_scalar:
    vmovsd  (%rax), %xmm1   # A
    vmovsd  (%rcx), %xmm2   # B
    vmulpd  %xmm3, %xmm1, %xmm2  # A*B
    vaddpd  %xmm0, %xmm0, %xmm3  # acc += A*B
    addq    $8, %rax
    addq    %r11, %rcx
    incq    %rdi
    cmpq    %rbx, %rdi
    jl      k_loop_scalar
    
end_k_scalar:
    # Update C
    vmovsd  (%rbp), %xmm1   # C
    vmulpd  %xmm2, %xmm1, %xmm1  # beta * C
    vmulpd  %xmm3, %xmm0, %xmm0  # alpha * acc
    vaddpd  %xmm4, %xmm2, %xmm0  # sum
    vmovsd  %xmm4, (%rbp)   # Store C
    
    addq    $1, %r8         # j++
    jmp     scalar_j_loop

end_i_increment:
    incq    %r10
    jmp     loop_i

end_i:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
