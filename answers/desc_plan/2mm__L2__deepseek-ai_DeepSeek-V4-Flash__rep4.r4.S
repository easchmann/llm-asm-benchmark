    .text
    .globl mm2
    .type mm2, @function

mm2:
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Save the original stack pointer BEFORE pushes to access arguments
    movq  %rsp, %rbp
    
    # Save size parameters in callee-saved registers
    movq  %rdi, %r12          # ni
    movq  %rsi, %r13          # nj
    movq  %rdx, %r14          # nk
    movq  %rcx, %r15          # nl
    
    # Save pointer parameters on stack (they are in registers r8, r9 and on original stack)
    # After 6 pushes, rbp points to original rsp, so:
    #   [rbp]     = return address
    #   [rbp+8]   = B
    #   [rbp+16]  = C
    #   [rbp+24]  = D
    # We need to save tmp(r8), A(r9), B, C, D
    
    # Store on stack in order: tmp, A, B, C, D (using sub and stores)
    subq  $40, %rsp            # allocate 40 bytes = 5 pointers
    
    movq  %r8, 0(%rsp)         # tmp
    movq  %r9, 8(%rsp)         # A
    movq  8(%rbp), %rax        # B from original stack
    movq  %rax, 16(%rsp)
    movq  16(%rbp), %rax       # C from original stack
    movq  %rax, 24(%rsp)
    movq  24(%rbp), %rax       # D from original stack
    movq  %rax, 32(%rsp)
    
    # Phase 1: Zero tmp (ni*nj doubles)
    movq  %r12, %rax
    imulq %r13, %rax           # rax = ni*nj
    movq  %rax, %rcx           # rcx = count
    movq  0(%rsp), %rdi        # rdi = tmp
    vxorpd %ymm0, %ymm0, %ymm0
    
    # Zero vectorized
.zero_loop_vec:
    cmpq  $4, %rcx
    jl    .zero_loop_scalar
    vmovupd %ymm0, (%rdi)
    addq  $32, %rdi
    subq  $4, %rcx
    jmp   .zero_loop_vec
.zero_loop_scalar:
    testq %rcx, %rcx
    jz    .zero_done
    movq  $0, (%rdi)
    addq  $8, %rdi
    decq  %rcx
    jmp   .zero_loop_scalar
.zero_done:

    # Phase 2: tmp = alpha*A*B
    movq  8(%rsp), %r9         # r9 = A
    movq  16(%rsp), %r10       # r10 = B
    movq  0(%rsp), %r8         # r8 = tmp
    
    xorq  %rbx, %rbx           # i = 0
.outer_i:
    cmpq  %r12, %rbx
    jge   .phase2_done
    
    xorq  %rbp, %rbp           # k = 0 (using rbp as k loop counter)
.inner_k:
    cmpq  %r14, %rbp
    jge   .outer_i_end
    
    # Compute A[i][k] = r9 + (i*nk + k)*8
    movq  %rbx, %rax
    imulq %r14, %rax
    addq  %rbp, %rax
    vmovsd (%r9,%rax,8), %xmm2
    vmulsd %xmm0, %xmm2, %xmm2  # a_ik = alpha * A[i][k]
    vbroadcastsd %xmm2, %ymm2   # broadcast a_ik to 4 lanes
    
    # tmp row = r8 + i*nj*8
    movq  %rbx, %rax
    imulq %r13, %rax
    leaq  (%r8,%rax,8), %rsi    # rsi = tmp[i]
    
    # B row = r10 + k*nj*8
    movq  %rbp, %rax
    imulq %r13, %rax
    leaq  (%r10,%rax,8), %rdi   # rdi = B[k]
    
    # j loop
    xorq  %rcx, %rcx            # j = 0
.vector_j_loop:
    cmpq  %r13, %rcx
    jge   .vector_j_done
    movq  %r13, %rax
    subq  %rcx, %rax
    cmpq  $4, %rax
    jl    .scalar_j_loop
    
    vmovupd (%rdi,%rcx,8), %ymm3
    vmovupd (%rsi,%rcx,8), %ymm4
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%rsi,%rcx,8)
    addq  $4, %rcx
    jmp   .vector_j_loop

.vector_j_done:
    jmp   .scalar_j_done

.scalar_j_loop:
    cmpq  %r13, %rcx
    jge   .scalar_j_done
    vmovsd (%rdi,%rcx,8), %xmm3
    vmulsd %xmm2, %xmm3, %xmm3
    vmovsd (%rsi,%rcx,8), %xmm4
    vaddsd %xmm3, %xmm4, %xmm4
    vmovsd %xmm4, (%rsi,%rcx,8)
    incq  %rcx
    jmp   .scalar_j_loop
.scalar_j_done:
    incq  %rbp
    jmp   .inner_k

.outer_i_end:
    incq  %rbx
    jmp   .outer_i

.phase2_done:

    # Phase 3: scale D by beta
    movq  32(%rsp), %rdx       # rdx = D
    vbroadcastsd %xmm1, %ymm1   # broadcast beta
    
    xorq  %rbx, %rbx           # i = 0
.scale_i_loop:
    cmpq  %r12, %rbx
    jge   .scale_done
    
    movq  %rbx, %rax
    imulq %r15, %rax           # i*nl
    leaq  (%rdx,%rax,8), %rsi  # rsi = D[i]
    
    xorq  %rcx, %rcx           # l = 0
.scale_l_vec:
    cmpq  %r15, %rcx
    jge   .scale_l_vec_done
    movq  %r15, %rax
    subq  %rcx, %rax
    cmpq  $4, %rax
    jl    .scale_l_scalar
    
    vmovupd (%rsi,%rcx,8), %ymm3
    vmulpd  %ymm1, %ymm3, %ymm3
    vmovupd %ymm3, (%rsi,%rcx,8)
    addq  $4, %rcx
    jmp   .scale_l_vec
.scale_l_vec_done:
    jmp   .scale_l_scalar_done

.scale_l_scalar:
    cmpq  %r15, %rcx
    jge   .scale_l_scalar_done
    vmovsd (%rsi,%rcx,8), %xmm3
    vmulsd %xmm1, %xmm3, %xmm3
    vmovsd %xmm3, (%rsi,%rcx,8)
    incq  %rcx
    jmp   .scale_l_scalar
.scale_l_scalar_done:
    incq  %rbx
    jmp   .scale_i_loop
.scale_done:

    # Phase 4: D += tmp*C
    movq  0(%rsp), %r8         # tmp
    movq  24(%rsp), %r11       # C
    movq  32(%rsp), %rdx       # D
    
    xorq  %rbx, %rbx           # i = 0
.dgemm_i_loop:
    cmpq  %r12, %rbx
    jge   .done
    
    # tmp row
    movq  %rbx, %rax
    imulq %r13, %rax
    leaq  (%r8,%rax,8), %rsi   # rsi = tmp[i]
    
    # D row
    movq  %rbx, %rax
    imulq %r15, %rax
    leaq  (%rdx,%rax,8), %rdi  # rdi = D[i]
    
    xorq  %rbp, %rbp           # j = 0
.dgemm_j_loop:
    cmpq  %r13, %rbp
    jge   .dgemm_i_end
    
    vmovsd (%rsi,%rbp,8), %xmm2
    vbroadcastsd %xmm2, %ymm2   # tmp_ij broadcast
    
    # C row
    movq  %rbp, %rax
    imulq %r15, %rax
    leaq  (%r11,%rax,8), %rcx   # rcx = C[j]
    
    xorq  %r9, %r9              # l = 0
.dgemm_l_vec:
    cmpq  %r15, %r9
    jge   .dgemm_l_vec_done
    movq  %r15, %rax
    subq  %r9, %rax
    cmpq  $4, %rax
    jl    .dgemm_l_scalar
    
    vmovupd (%rcx,%r9,8), %ymm3
    vmovupd (%rdi,%r9,8), %ymm4
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%rdi,%r9,8)
    addq  $4, %r9
    jmp   .dgemm_l_vec
.dgemm_l_vec_done:
    jmp   .dgemm_l_scalar_done

.dgemm_l_scalar:
    cmpq  %r15, %r9
    jge   .dgemm_l_scalar_done
    vmovsd (%rcx,%r9,8), %xmm3
    vmulsd %xmm2, %xmm3, %xmm3
    vmovsd (%rdi,%r9,8), %xmm4
    vaddsd %xmm3, %xmm4, %xmm4
    vmovsd %xmm4, (%rdi,%r9,8)
    incq  %r9
    jmp   .dgemm_l_scalar
.dgemm_l_scalar_done:
    incq  %rbp
    jmp   .dgemm_j_loop

.dgemm_i_end:
    incq  %rbx
    jmp   .dgemm_i_loop

.done:
    addq  $40, %rsp            # deallocate local space
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbp
    popq  %rbx
    ret
