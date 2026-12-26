.globl cg

cg:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    subq $96, rsp

    movq %rdi, %r12           # r12 = nx
    movq %rsi, %r13           # r13 = ny
    movq %rdx, %r14           # r14 = nz
    movq %rcx, %r15           # r15 = iters
    movq %r8, %rbx            # rbx = b
    movq %r9, %r8             # r8 = x
    movq 16(%rbp), %r9        # r9 = work

    # Calculate n = nx * ny * nz
    movq %r12, %rax
    imulq %r13, %rax
    imulq %r14, %rax
    movq %rax, (%rsp)         # [rsp] = n

    # Setup pointers
    movq %rax, %rcx
    shlq $3, %rcx             # rcx = n * 8
    leaq (%r9, %rcx), %r10    # r10 = p (work + n*8)
    leaq (%r10, %rcx), %r11   # r11 = temp (work + 2*n*8)

    # Initialize: r = b - A*x
    movq %r8, 8(%rsp)         # Save x
    movq %rbx, 16(%rsp)       # Save b
    movq %r8, %rdi            # x_in
    movq %r9, %rsi            # result
    movq %r9, 24(%rsp)
    call apply_laplacian      # Compute A*x into r9

    # r = b - A*x
    movq (%rsp), %rax
    movq 16(%rsp), %rbx
    xorq %rcx, %rcx
.init_r_loop:
    cmpq %rax, %rcx
    jge .init_r_done
    movsd (%rbx, %rcx, 8), %xmm0
    movsd (%r9, %rcx, 8), %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, (%r9, %rcx, 8)
    incq %rcx
    jmp .init_r_loop

.init_r_done:
    # p = r
    movq (%rsp), %rax
    xorq %rcx, %rcx
.init_p_loop:
    cmpq %rax, %rcx
    jge .init_p_done
    movsd (%r9, %rcx, 8), %xmm0
    movsd %xmm0, (%r10, %rcx, 8)
    incq %rcx
    jmp .init_p_loop

.init_p_done:
    # Main CG iteration loop
    xorq %rbx, %rbx           # iteration counter

.cg_loop:
    cmpq %r15, %rbx
    jge .cg_done

    # Compute rr = r . r
    xorpd %xmm0, %xmm0
    movq (%rsp), %rax
    xorq %rcx, %rcx
.compute_rr:
    cmpq %rax, %rcx
    jge .rr_computed
    movsd (%r9, %rcx, 8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    incq %rcx
    jmp .compute_rr

.rr_computed:
    movsd %xmm0, 32(%rsp)     # Save rr

    # Compute A*p
    movq %r10, %rdi           # x_in = p
    movq %r11, %rsi           # result = temp
    call apply_laplacian

    # Compute pAp = p . (A*p)
    xorpd %xmm0, %xmm0
    movq (%rsp), %rax
    xorq %rcx, %rcx
.compute_pAp:
    cmpq %rax, %rcx
    jge .pAp_computed
    movsd (%r10, %rcx, 8), %xmm1
    movsd (%r11, %rcx, 8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    incq %rcx
    jmp .compute_pAp

.pAp_computed:
    movsd %xmm0, 40(%rsp)     # Save pAp

    # Compute alpha = rr / pAp
    movsd 32(%rsp), %xmm0
    divsd 40(%rsp), %xmm0
    movsd %xmm0, 48(%rsp)     # Save alpha

    # Update x: x = x + alpha * p
    movq 8(%rsp), %r8
    movq (%rsp), %rax
    xorq %rcx, %rcx
.update_x_loop:
    cmpq %rax, %rcx
    jge .x_updated
    movsd (%r8, %rcx, 8), %xmm0
    movsd (%r10, %rcx, 8), %xmm1
    movsd 48(%rsp), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%r8, %rcx, 8)
    incq %rcx
    jmp .update_x_loop

.x_updated:
    # Update r: r = r - alpha * (A*p)
    movq (%rsp), %rax
    xorq %rcx, %rcx
.update_r_loop:
    cmpq %rax, %rcx
    jge .r_updated
    movsd (%r9, %rcx, 8), %xmm0
    movsd (%r11, %rcx, 8), %xmm1
    movsd 48(%rsp), %xmm2
    mulsd %xmm2, %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, (%r9, %rcx, 8)
    incq %rcx
    jmp .update_r_loop

.r_updated:
    # Compute new rr = r . r
    xorpd %xmm0, %xmm0
    movq (%rsp), %rax
    xorq %rcx, %rcx
.compute_new_rr:
    cmpq %rax, %rcx
    jge .new_rr_computed
    movsd (%r9, %rcx, 8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    incq %rcx
    jmp .compute_new_rr

.new_rr_computed:
    movsd %xmm0, 56(%rsp)     # Save new rr

    # Compute beta = new_rr / old_rr
    movsd 56(%rsp), %xmm0
    divsd 32(%rsp), %xmm0
    movsd %xmm0, 64(%rsp)     # Save beta

    # Update p: p = r + beta * p
    movq (%rsp), %rax
    xorq %rcx, %rcx
.update_p_loop:
    cmpq %rax, %rcx
    jge .p_updated
    movsd (%r9, %rcx, 8), %xmm0
    movsd (%r10, %rcx, 8), %xmm1
    movsd 64(%rsp), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%r10, %rcx, 8)
    incq %rcx
    jmp .update_p_loop

.p_updated:
    incq %rbx
    jmp .cg_loop

.cg_done:
    # Compute final r.r
    xorpd %xmm0, %xmm0
    movq (%rsp), %rax
    xorq %rcx, %rcx
.final_rr_loop:
    cmpq %rax, %rcx
    jge .final_rr_done
    movsd (%r9, %rcx, 8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    incq %rcx
    jmp .final_rr_loop

.final_rr_done:
    addq $96, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

# apply_laplacian: Apply 3D 7-point Laplacian
# Input: rdi = input vector (size n), rsi = output vector (size n)
# Uses: r12 = nx, r13 = ny, r14 = nz, [rsp] = n
apply_laplacian:
    push %rbp
    movq %rsp, %rbp
    push %rbx
    push %r8
    push %r9
    push %r10

    movq 40(%rsp), %rax       # n
    xorq %r8, %r8             # i = 0
.lap_i:
    cmpq %r12, %r8
    jge .lap_done

    xorq %r9, %r9             # j = 0
.lap_j:
    cmpq %r13, %r9
    jge .lap_i_next

    xorq %r10, %r10           # k = 0
.lap_k:
    cmpq %r14, %r10
    jge .lap_j_next

    # Calculate index: (i*ny + j)*nz + k
    movq %r8, %rbx
    imulq %r13, %rbx
    addq %r9, %rbx
    imulq %r14, %rbx
    addq %r10, %rbx

    # Load center value and multiply by 6
    movsd (%rdi, %rbx, 8), %xmm0
    mulsd const_6(%rip), %xmm0

    # Subtract neighbors (if they exist)
    # -u(i-1,j,k)
    cmpq $0, %r8
    je .skip_im
    movq %r8, %rax
    decq %rax
    imulq %r13, %rax
    addq %r9, %rax
    imulq %r14, %rax
    addq %r10, %rax
    movsd (%rdi, %rax, 8), %xmm1
    subsd %xmm1, %xmm0
.skip_im:

    # -u(i+1,j,k)
    movq %r8, %rax
    incq %rax
    cmpq %r12, %rax
    jge .skip_ip
    imulq %r13, %rax
    addq %r9, %rax
    imulq %r14, %rax
    addq %r10, %rax
    movsd (%rdi, %rax, 8), %xmm1
    subsd %xmm1, %xmm0
.skip_ip:

    # -u(i,j-1,k)
    cmpq $0, %r9
    je .skip_jm
    movq %r8, %rax
    imulq %r13, %rax
    movq %r9, %rcx
    decq %rcx
    addq %rcx, %rax
    imulq %r14, %rax
    addq %r10, %rax
    movsd (%rdi, %rax, 8), %xmm1
    subsd %xmm1, %xmm0
.skip_jm:

    # -u(i,j+1,k)
    movq %r9, %rax
    incq %rax
    cmpq %r13, %rax
    jge .skip_jp
    movq %r8, %rax
    imulq %r13, %rax
    movq %r9, %rcx
    incq %rcx
    addq %rcx, %rax
    imulq %r14, %rax
    addq %r10, %rax
    movsd (%rdi, %rax, 8), %xmm1
    subsd %xmm1, %xmm0
.skip_jp:

    # -u(i,j,k-1)
    cmpq $0, %r10
    je .skip_km
    movq %r8, %rax
    imulq %r13, %rax
    addq %r9, %rax
    imulq %r14, %rax
    movq %r10, %rcx
    decq %rcx
    addq %rcx, %rax
    movsd (%rdi, %rax, 8), %xmm1
    subsd %xmm1, %xmm0
.skip_km:

    # -u(i,j,k+1)
    movq %r10, %rax
    incq %rax
    cmpq %r14, %rax
    jge .skip_kp
    movq %r8, %rax
    imulq %r13, %rax
    addq %r9, %rax
    imulq %r14, %rax
    movq %r10, %rcx
    incq %rcx
    addq %rcx, %rax
    movsd (%rdi, %rax, 8), %xmm1
    subsd %xmm1, %xmm0
.skip_kp:

    # Store result
    movq %r8, %rax
    imulq %r13, %rax
    addq %r9, %rax
    imulq %r14, %rax
    addq %r10, %rax
    movsd %xmm0, (%rsi, %rax, 8)

    incq %r10
    jmp .lap_k

.lap_j_next:
    incq %r9
    jmp .lap_j

.lap_i_next:
    incq %r8
    jmp .lap_i

.lap_done:
    pop %r10
    pop %r9
    pop %r8
    pop %rbx
    pop %rbp
    ret

.section .data
.align 8
const_6: .double 6.0
