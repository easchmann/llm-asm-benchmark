.globl cg

cg:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $96, %rsp

    mov %rdi, %r12           # r12 = nx
    mov %rsi, %r13           # r13 = ny
    mov %rdx, %r14           # r14 = nz
    mov %rcx, %r15           # r15 = iters
    mov %r8, %rbx            # rbx = b
    mov %r9, %r8             # r8 = x
    mov 16(%rbp), %r9        # r9 = work

    # Calculate n = nx * ny * nz
    mov %r12, %rax
    imul %r13, %rax
    imul %r14, %rax
    mov %rax, (%rsp)         # [rsp] = n

    # Setup pointers
    mov %rax, %rcx
    shl $3, %rcx             # rcx = n * 8
    lea (%r9, %rcx), %r10    # r10 = p (work + n*8)
    lea (%r10, %rcx), %r11   # r11 = temp (work + 2*n*8)

    # Initialize: r = b - A*x
    mov %r8, 8(%rsp)         # Save x
    mov %rbx, 16(%rsp)       # Save b
    mov %r8, %rdi            # x_in
    mov %r9, %rsi            # result
    call apply_laplacian      # Compute A*x into r9

    # r = b - A*x
    mov (%rsp), %rax
    mov 16(%rsp), %rbx
    xor %rcx, %rcx
.init_r_loop:
    cmp %rax, %rcx
    jge .init_r_done
    movsd (%rbx, %rcx, 8), %xmm0
    movsd (%r9, %rcx, 8), %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, (%r9, %rcx, 8)
    inc %rcx
    jmp .init_r_loop

.init_r_done:
    # p = r
    mov (%rsp), %rax
    xor %rcx, %rcx
.init_p_loop:
    cmp %rax, %rcx
    jge .init_p_done
    movsd (%r9, %rcx, 8), %xmm0
    movsd %xmm0, (%r10, %rcx, 8)
    inc %rcx
    jmp .init_p_loop

.init_p_done:
    # Main CG iteration loop
    xor %rbx, %rbx           # iteration counter

.cg_loop:
    cmp %r15, %rbx
    jge .cg_done

    # Compute rr = r . r
    xorpd %xmm0, %xmm0
    mov (%rsp), %rax
    xor %rcx, %rcx
.compute_rr:
    cmp %rax, %rcx
    jge .rr_computed
    movsd (%r9, %rcx, 8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    inc %rcx
    jmp .compute_rr

.rr_computed:
    movsd %xmm0, 32(%rsp)     # Save rr

    # Compute A*p
    mov %r10, %rdi           # x_in = p
    mov %r11, %rsi           # result = temp
    call apply_laplacian

    # Compute pAp = p . (A*p)
    xorpd %xmm0, %xmm0
    mov (%rsp), %rax
    xor %rcx, %rcx
.compute_pAp:
    cmp %rax, %rcx
    jge .pAp_computed
    movsd (%r10, %rcx, 8), %xmm1
    movsd (%r11, %rcx, 8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    inc %rcx
    jmp .compute_pAp

.pAp_computed:
    movsd %xmm0, 40(%rsp)     # Save pAp

    # Compute alpha = rr / pAp
    movsd 32(%rsp), %xmm0
    divsd 40(%rsp), %xmm0
    movsd %xmm0, 48(%rsp)     # Save alpha

    # Update x: x = x + alpha * p
    mov 8(%rsp), %r8
    mov (%rsp), %rax
    xor %rcx, %rcx
.update_x_loop:
    cmp %rax, %rcx
    jge .x_updated
    movsd (%r8, %rcx, 8), %xmm0
    movsd (%r10, %rcx, 8), %xmm1
    movsd 48(%rsp), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%r8, %rcx, 8)
    inc %rcx
    jmp .update_x_loop

.x_updated:
    # Update r: r = r - alpha * (A*p)
    mov (%rsp), %rax
    xor %rcx, %rcx
.update_r_loop:
    cmp %rax, %rcx
    jge .r_updated
    movsd (%r9, %rcx, 8), %xmm0
    movsd (%r11, %rcx, 8), %xmm1
    movsd 48(%rsp), %xmm2
    mulsd %xmm2, %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, (%r9, %rcx, 8)
    inc %rcx
    jmp .update_r_loop

.r_updated:
    # Compute new rr = r . r
    xorpd %xmm0, %xmm0
    mov (%rsp), %rax
    xor %rcx, %rcx
.compute_new_rr:
    cmp %rax, %rcx
    jge .new_rr_computed
    movsd (%r9, %rcx, 8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    inc %rcx
    jmp .compute_new_rr

.new_rr_computed:
    movsd %xmm0, 56(%rsp)     # Save new rr

    # Compute beta = new_rr / old_rr
    movsd 56(%rsp), %xmm0
    divsd 32(%rsp), %xmm0
    movsd %xmm0, 64(%rsp)     # Save beta

    # Update p: p = r + beta * p
    mov (%rsp), %rax
    xor %rcx, %rcx
.update_p_loop:
    cmp %rax, %rcx
    jge .p_updated
    movsd (%r9, %rcx, 8), %xmm0
    movsd (%r10, %rcx, 8), %xmm1
    movsd 64(%rsp), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%r10, %rcx, 8)
    inc %rcx
    jmp .update_p_loop

.p_updated:
    inc %rbx
    jmp .cg_loop

.cg_done:
    # Compute final r.r
    xorpd %xmm0, %xmm0
    mov (%rsp), %rax
    xor %rcx, %rcx
.final_rr_loop:
    cmp %rax, %rcx
    jge .final_rr_done
    movsd (%r9, %rcx, 8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    inc %rcx
    jmp .final_rr_loop

.final_rr_done:
    add $96, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

# apply_laplacian: Apply 3D 7-point Laplacian
# Input: rdi = input vector (size n), rsi = output vector (size n)
# Uses: r12 = nx, r13 = ny, r14 = nz, [rsp] = n (from parent frame)
apply_laplacian:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r8
    push %r9
    push %r10

    mov (%r15 - %r15), %rax   # dummy to access parent frame
    mov 8(%rbp), %rax         # n from parent frame stack
    xor %r8, %r8              # i = 0
.lap_i:
    cmp %r12, %r8
    jge .lap_done

    xor %r9, %r9              # j = 0
.lap_j:
    cmp %r13, %r9
    jge .lap_i_next

    xor %r10, %r10            # k = 0
.lap_k:
    cmp %r14, %r10
    jge .lap_j_next

    # Calculate index: (i*ny + j)*nz + k
    mov %r8, %rbx
    imul %r13, %rbx
    add %r9, %rbx
    imul %r14, %rbx
    add %r10, %rbx

    # Load center value and multiply by 6
    movsd (%rdi, %rbx, 8), %xmm0
    movsd const_6(%rip), %xmm7
    mulsd %xmm7, %xmm0

    # Subtract neighbors (if they exist)
    # -u(i-1,j,k)
    cmp $0, %r8
    je .skip_im
    mov %r8, %rax
    dec %rax
    imul %r13, %rax
    add %r9, %rax
    imul %r14, %rax
    add %r10, %rax
    movsd (%rdi, %rax, 8), %xmm1
    subsd %xmm1, %xmm0
.skip_im:

    # -u(i+1,j,k)
    mov %r8, %rax
    inc %rax
    cmp %r12, %rax
    jge .skip_ip
    dec %rax
    imul %r13, %rax
    add %r9, %rax
    imul %r14, %rax
    add %r10, %rax
    mov %r8, %rcx
    inc %rcx
    imul %r13, %rcx
    add %r9, %rcx
    imul %r14, %rcx
    add %r10, %rcx
    movsd (%rdi, %rcx, 8), %xmm1
    subsd %xmm1, %xmm0
.skip_ip:

    # -u(i,j-1,k)
    cmp $0, %r9
    je .skip_jm
    mov %r8, %rax
    imul %r13, %rax
    mov %r9, %rcx
    dec %rcx
    add %rcx, %rax
    imul %r14, %rax
    add %r10, %rax
    movsd (%rdi, %rax, 8), %xmm1
    subsd %xmm1, %xmm0
.skip_jm:

    # -u(i,j+1,k)
    mov %r9, %rax
    inc %rax
    cmp %r13, %rax
    jge .skip_jp
    mov %r8, %rcx
    imul %r13, %rcx
    mov %r9, %rax
    inc %rax
    add %rax, %rcx
    imul %r14, %rcx
    add %r10, %rcx
    movsd (%rdi, %rcx, 8), %xmm1
    subsd %xmm1, %xmm0
.skip_jp:

    # -u(i,j,k-1)
    cmp $0, %r10
    je .skip_km
    mov %r8, %rax
    imul %r13, %rax
    add %r9, %rax
    imul %r14, %rax
    mov %r10, %rcx
    dec %rcx
    add %rcx, %rax
    movsd (%rdi, %rax, 8), %xmm1
    subsd %xmm1, %xmm0
.skip_km:

    # -u(i,j,k+1)
    mov %r10, %rax
    inc %rax
    cmp %r14, %rax
    jge .skip_kp
    mov %r8, %rax
    imul %r13, %rax
    add %r9, %rax
    imul %r14, %rax
    mov %r10, %rcx
    inc %rcx
    add %rcx, %rax
    movsd (%rdi, %rax, 8), %xmm1
    subsd %xmm1, %xmm0
.skip_kp:

    # Store result
    mov %r8, %rax
    imul %r13, %rax
    add %r9, %rax
    imul %r14, %rax
    add %r10, %rax
    movsd %xmm0, (%rsi, %rax, 8)

    inc %r10
    jmp .lap_k

.lap_j_next:
    inc %r9
    jmp .lap_j

.lap_i_next:
    inc %r8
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
