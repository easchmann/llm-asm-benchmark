.section .text
.globl cg

cg:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $80, %rsp
    
    movq %rdi, (%rsp)            # nx at [rsp+0]
    movq %rsi, 8(%rsp)           # ny at [rsp+8]
    movq %rdx, 16(%rsp)          # nz at [rsp+16]
    movq %rcx, 24(%rsp)          # iters at [rsp+24]
    movq %r8, 32(%rsp)           # b at [rsp+32]
    movq %r9, 40(%rsp)           # x at [rsp+40]
    movq 16(%rbp), %r10
    movq %r10, 48(%rsp)          # work at [rsp+48]
    
    # Calculate n = nx * ny * nz
    movq %rdi, %rax
    imulq %rsi, %rax
    imulq %rdx, %rax
    movq %rax, 56(%rsp)          # n at [rsp+56]
    
    # Calculate ny*nz
    movq %rsi, %rax
    imulq %rdx, %rax
    movq %rax, 64(%rsp)          # ny*nz at [rsp+64]
    
    # Set up pointers: r11=r, r13=p, r14=q
    movq 48(%rsp), %r10          # work base
    movq %r10, %r11              # r = work
    movq 56(%rsp), %r12          # n (in elements)
    movq %r10, %r13              # p = work (will adjust)
    movq %r10, %r14              # q = work (will adjust)
    leaq (%r13,%r12,8), %r13     # p = work + n*8
    leaq (%r13,%r12,8), %r14     # q = work + 2*n*8
    
    # First apply: apply(x, q)
    xorq %r15, %r15
.L_apply_i:
    cmpq (%rsp), %r15
    jge .L_apply_i_done
    
    xorq %rbx, %rbx
.L_apply_j:
    cmpq 8(%rsp), %rbx
    jge .L_apply_j_done
    
    xorq %rcx, %rcx
.L_apply_k:
    cmpq 16(%rsp), %rcx
    jge .L_apply_k_done
    
    # Calculate index c = (i*ny + j)*nz + k
    movq %r15, %rax
    imulq 8(%rsp), %rax          # rax = i*ny
    addq %rbx, %rax              # rax = i*ny + j
    imulq 16(%rsp), %rax         # rax = (i*ny + j)*nz
    addq %rcx, %rax              # rax = c
    
    # Load x[c] and compute 6.0 * x[c]
    movq 40(%rsp), %r8           # x pointer
    movsd (%r8,%rax,8), %xmm0
    mulsd const_6(%rip), %xmm0
    
    # Boundary check: i > 0
    testq %r15, %r15
    jz .L_skip_im
    movq %rax, %r9
    subq 64(%rsp), %r9
    subsd (%r8,%r9,8), %xmm0
.L_skip_im:
    
    # Boundary check: i < nx-1
    movq %r15, %r9
    incq %r9
    cmpq (%rsp), %r9
    jge .L_skip_ip
    movq %rax, %r9
    addq 64(%rsp), %r9
    subsd (%r8,%r9,8), %xmm0
.L_skip_ip:
    
    # Boundary check: j > 0
    testq %rbx, %rbx
    jz .L_skip_jm
    movq %rax, %r9
    subq 16(%rsp), %r9
    subsd (%r8,%r9,8), %xmm0
.L_skip_jm:
    
    # Boundary check: j < ny-1
    movq %rbx, %r9
    incq %r9
    cmpq 8(%rsp), %r9
    jge .L_skip_jp
    movq %rax, %r9
    addq 16(%rsp), %r9
    subsd (%r8,%r9,8), %xmm0
.L_skip_jp:
    
    # Boundary check: k > 0
    testq %rcx, %rcx
    jz .L_skip_km
    subsd -8(%r8,%rax,8), %xmm0
.L_skip_km:
    
    # Boundary check: k < nz-1
    movq %rcx, %r9
    incq %r9
    cmpq 16(%rsp), %r9
    jge .L_skip_kp
    subsd 8(%r8,%rax,8), %xmm0
.L_skip_kp:
    
    # Store result in q[c]
    movsd %xmm0, (%r14,%rax,8)
    
    incq %rcx
    jmp .L_apply_k
.L_apply_k_done:
    incq %rbx
    jmp .L_apply_j
.L_apply_j_done:
    incq %r15
    jmp .L_apply_i
.L_apply_i_done:
    
    # Initialize r and p: r[i] = b[i] - q[i], p[i] = r[i]
    xorq %rax, %rax
.L_init:
    cmpq 56(%rsp), %rax
    jge .L_init_done
    
    movq 32(%rsp), %r8           # b pointer
    movsd (%r8,%rax,8), %xmm0
    subsd (%r14,%rax,8), %xmm0
    
    movsd %xmm0, (%r11,%rax,8)
    movsd %xmm0, (%r13,%rax,8)
    
    incq %rax
    jmp .L_init
.L_init_done:
    
    # Compute rr = dot(r, r)
    xorpd %xmm0, %xmm0
    xorq %rax, %rax
.L_dot_rr:
    cmpq 56(%rsp), %rax
    jge .L_dot_rr_done
    
    movsd (%r11,%rax,8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    
    incq %rax
    jmp .L_dot_rr
.L_dot_rr_done:
    movsd %xmm0, 72(%rsp)
    
    # Main CG loop
    xorq %r15, %r15
.L_cg_main:
    cmpq 24(%rsp), %r15
    jge .L_cg_done
    
    # apply(p, q)
    xorq %rbx, %rbx
.L_apply2_i:
    cmpq (%rsp), %rbx
    jge .L_apply2_i_done
    
    xorq %rcx, %rcx
.L_apply2_j:
    cmpq 8(%rsp), %rcx
    jge .L_apply2_j_done
    
    xorq %rdx, %rdx
.L_apply2_k:
    cmpq 16(%rsp), %rdx
    jge .L_apply2_k_done
    
    # Calculate index
    movq %rbx, %rax
    imulq 8(%rsp), %rax
    addq %rcx, %rax
    imulq 16(%rsp), %rax
    addq %rdx, %rax
    
    # Load p[c] and compute 6.0 * p[c]
    movsd (%r13,%rax,8), %xmm0
    mulsd const_6(%rip), %xmm0
    
    # Boundary checks
    testq %rbx, %rbx
    jz .L_apply2_skip_im
    movq %rax, %r8
    subq 64(%rsp), %r8
    subsd (%r13,%r8,8), %xmm0
.L_apply2_skip_im:
    
    movq %rbx, %r8
    incq %r8
    cmpq (%rsp), %r8
    jge .L_apply2_skip_ip
    movq %rax, %r8
    addq 64(%rsp), %r8
    subsd (%r13,%r8,8), %xmm0
.L_apply2_skip_ip:
    
    testq %rcx, %rcx
    jz .L_apply2_skip_jm
    movq %rax, %r8
    subq 16(%rsp), %r8
    subsd (%r13,%r8,8), %xmm0
.L_apply2_skip_jm:
    
    movq %rcx, %r8
    incq %r8
    cmpq 8(%rsp), %r8
    jge .L_apply2_skip_jp
    movq %rax, %r8
    addq 16(%rsp), %r8
    subsd (%r13,%r8,8), %xmm0
.L_apply2_skip_jp:
    
    testq %rdx, %rdx
    jz .L_apply2_skip_km
    subsd -8(%r13,%rax,8), %xmm0
.L_apply2_skip_km:
    
    movq %rdx, %r8
    incq %r8
    cmpq 16(%rsp), %r8
    jge .L_apply2_skip_kp
    subsd 8(%r13,%rax,8), %xmm0
.L_apply2_skip_kp:
    
    # Store result in q[c]
    movsd %xmm0, (%r14,%rax,8)
    
    incq %rdx
    jmp .L_apply2_k
.L_apply2_k_done:
    incq %rcx
    jmp .L_apply2_j
.L_apply2_j_done:
    incq %rbx
    jmp .L_apply2_i
.L_apply2_i_done:
    
    # Compute dot(p, q)
    xorpd %xmm0, %xmm0
    xorq %rax, %rax
.L_dot_pq:
    cmpq 56(%rsp), %rax
    jge .L_dot_pq_done
    
    movsd (%r13,%rax,8), %xmm1
    mulsd (%r14,%rax,8), %xmm1
    addsd %xmm1, %xmm0
    
    incq %rax
    jmp .L_dot_pq
.L_dot_pq_done:
    
    # alpha = rr / dot(p, q)
    movsd 72(%rsp), %xmm1
    divsd %xmm0, %xmm1
    
    # Update x and r
    xorq %rax, %rax
.L_update:
    cmpq 56(%rsp), %rax
    jge .L_update_done
    
    # x[i] += alpha * p[i]
    movsd (%r13,%rax,8), %xmm0
    mulsd %xmm1, %xmm0
    movq 40(%rsp), %r8
    addsd (%r8,%rax,8), %xmm0
    movsd %xmm0, (%r8,%rax,8)
    
    # r[i] -= alpha * q[i]
    movsd (%r14,%rax,8), %xmm0
    mulsd %xmm1, %xmm0
    movsd (%r11,%rax,8), %xmm2
    subsd %xmm0, %xmm2
    movsd %xmm2, (%r11,%rax,8)
    
    incq %rax
    jmp .L_update
.L_update_done:
    
    # Compute rr_new = dot(r, r)
    xorpd %xmm0, %xmm0
    xorq %rax, %rax
.L_dot_rr_new:
    cmpq 56(%rsp), %rax
    jge .L_dot_rr_new_done
    
    movsd (%r11,%rax,8), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm0
    
    incq %rax
    jmp .L_dot_rr_new
.L_dot_rr_new_done:
    
    # Save rr_new before computing beta
    movsd %xmm0, %xmm3
    
    # beta = rr_new / rr
    movsd 72(%rsp), %xmm2
    divsd %xmm2, %xmm0
    
    # rr = rr_new
    movsd %xmm3, 72(%rsp)
    
    # Update p = r + beta * p
    xorq %rax, %rax
.L_update_p:
    cmpq 56(%rsp), %rax
    jge .L_update_p_done
    
    movsd (%r13,%rax,8), %xmm2
    mulsd %xmm0, %xmm2
    addsd (%r11,%rax,8), %xmm2
    movsd %xmm2, (%r13,%rax,8)
    
    incq %rax
    jmp .L_update_p
.L_update_p_done:
    
    incq %r15
    jmp .L_cg_main
    
.L_cg_done:
    
    # Return rr
    movsd 72(%rsp), %xmm0
    
    addq $80, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.section .rodata
.align 8
const_6:
    .double 6.0
