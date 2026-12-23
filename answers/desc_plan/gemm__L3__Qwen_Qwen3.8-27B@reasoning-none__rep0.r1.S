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
    # C_row = C + i * (nj * 8)
    # We compute these once per i iteration.
    
    # A_row_ptr
    movq    %r10, %rax
    imulq   %rbx, %rax
    shlq    $3, %rax
    addq    %r12, %rax
    movq    %rax, %r9       # r9 = A_row_ptr (temporary, will be reused per j block)
    
    # C_row_ptr
    movq    %r10, %rax
    imulq   %r11, %rax
    addq    %r14, %rax
    movq    %rax, %r8       # r8 = C_row_ptr (we will use r10 for j index? No, r10 is i. 
                             # Let's use r11 for j? No, r11 is stride.
                             # Let's use r12? No, A.
                             # Let's use r13? No, B.
                             # Let's use r14? No, C base.
                             # Let's use r15? No, ni.
                             # Let's use rbx? No, nk.
                             # Let's use rcx? Caller saved, free.
                             # Let's use rdx? Caller saved, free.
                             # Let's use rsi? nj.
                             # Let's use rdi? Caller saved, free.
                             
                             # We need a register for j_vec. Let's use r11? No.
                             # Let's use rdi for j_vec.
    
    xorl    %rdi, %rdi      # rdi = j_vec = 0

vec_j_loop:
    # Check if j_vec + 4 <= nj
    leaq    4(%rdi), %rax
    cmpq    %rsi, %rax
    jg      end_vec_j
    
    # A_ptr = A_row_ptr (r9)
    movq    %r9, %rcx       # rcx = A_ptr
    
    # B_ptr = B + j_vec * 8
    movq    %rdi, %rax
    shlq    $3, %rax
    addq    %r13, %rax      # rax = B_ptr
    
    # C_col_ptr = C_row_ptr (r8) + j_vec * 8
    movq    %rdi, %rdx
    shlq    $3, %rdx
    addq    %r8, %rdx       # rdx = C_col_ptr
    
    # k = 0
    xorl    %r10d, %r10d    # r10 = k (Wait, r10 was i. We need a new register for k.
                             # We can use r11? No, stride.
                             # Let's use r12? No, A.
                             # Let's use r13? No, B.
                             # Let's use r14? No, C.
                             # Let's use r15? No, ni.
                             # Let's use rbx? No, nk.
                             # Let's use rdi? No, j_vec.
                             # Let's use rcx? No, A_ptr.
                             # Let's use rax? No, B_ptr.
                             # Let's use rdx? No, C_ptr.
                             # Let's use rsi? No, nj.
                             # Let's use rbp? Callee saved, we can use it temporarily? 
                             # Or just use r10? But r10 is i. We are in loop_i, so i is fixed.
                             # We can overwrite r10 for k loop, then restore i? 
                             # No, we need i for next j block? No, i is constant in inner loops.
                             # But we need i for the NEXT i iteration.
                             # So we must preserve i.
                             # Let's save i in rbx? No, nk.
                             # Let's save i in r11? No, stride.
                             # Let's use rbp for k.
                             
                             # Actually, let's just use r10 for k, and save i in r11? 
                             # No, r11 is stride.
                             # Let's save i in rbx? No.
                             # Let's use a different register for stride.
                             # Let's recalculate stride if needed? No.
                             # Let's use r12 for k? No, A.
                             # Let's use r13 for k? No, B.
                             # Let's use r14 for k? No, C.
                             # Let's use r15 for k? No, ni.
                             # Let's use rdi for k? No, j_vec.
                             # Let's use rbp for k.
                             
    xorl    %ebp, %ebp      # ebp = k
                            
    # Accumulator ymm0 = 0
    vpxor   %ymm0, %ymm0, %ymm0
    
    # k loop
    testq   %rbx, %rbx
    je      end_k_vec
    
k_loop_vec:
    vmovsd  (%rcx), %xmm1   # xmm1 = A[i][k]
    vbroadcastsd %xmm1, %ymm1  # ymm1 = A
    vmovupd (%rax), %ymm4   # ymm4 = B[k][j..j+3]
    vmulpd  %ymm5, %ymm1, %ymm4  # ymm5 = A * B
    vaddpd  %ymm0, %ymm0, %ymm5  # ymm0 += ymm5
    
    addq    $8, %rcx          # A_ptr += 8
    addq    %r11, %rax        # B_ptr += nj * 8
    incq    %rbp              # k++
    cmpq    %rbx, %rbp
    jl      k_loop_vec
    
end_k_vec:
    # Update C
    vmovupd (%rdx), %ymm1     # ymm1 = C[i][j..j+3]
    vmulpd  %ymm1, %ymm3, %ymm1  # ymm1 = beta * C
    vmulpd  %ymm0, %ymm2, %ymm0  # ymm0 = alpha * acc
    vaddpd  %ymm0, %ymm1, %ymm0  # ymm0 = beta*C + alpha*acc
    vmovupd %ymm0, (%rdx)     # Store C
    
    # Next j_vec
    addq    $4, %rdi
    jmp     vec_j_loop

end_vec_j:
    # Scalar remainder
    # rdi holds j_vec, which is >= nj - 3? No, j_vec + 4 > nj.
    # So remaining j are from rdi to nj-1.
    
    cmpq    %rdi, %rsi
    jge     end_i_increment
    
scalar_j_loop:
    cmpq    %rdi, %rsi
    jge     end_i_increment
    
    # A_ptr = A_row_ptr (r9)
    movq    %r9, %rcx       # rcx = A_ptr
    
    # B_ptr = B + j * 8
    movq    %rdi, %rax
    shlq    $3, %rax
    addq    %r13, %rax      # rax = B_ptr
    
    # C_col_ptr = C_row_ptr (r8) + j * 8
    movq    %rdi, %rdx
    shlq    $3, %rdx
    addq    %r8, %rdx       # rdx = C_col_ptr
    
    # k = 0
    xorl    %ebp, %ebp      # ebp = k
    
    # Accumulator xmm0 = 0
    vpxor   %xmm0, %xmm0, %xmm0
    
    testq   %rbx, %rbx
    je      end_k_scalar
    
k_loop_scalar:
    vmovsd  (%rcx), %xmm1   # A
    vmovsd  (%rax), %xmm2   # B
    vmulpd  %xmm3, %xmm1, %xmm2  # A*B
    vaddpd  %xmm0, %xmm0, %xmm3  # acc += A*B
    
    addq    $8, %rcx
    addq    %r11, %rax
    incq    %rbp
    cmpq    %rbx, %rbp
    jl      k_loop_scalar
    
end_k_scalar:
    # Update C
    vmovsd  (%rdx), %xmm1   # C
    vmulpd  %xmm1, %xmm3, %xmm1  # beta * C
    vmulpd  %xmm0, %xmm2, %xmm0  # alpha * acc
    vaddpd  %xmm0, %xmm1, %xmm0  # sum
    vmovsd  %xmm0, (%rdx)   # Store C
    
    addq    $1, %rdi        # j++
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
