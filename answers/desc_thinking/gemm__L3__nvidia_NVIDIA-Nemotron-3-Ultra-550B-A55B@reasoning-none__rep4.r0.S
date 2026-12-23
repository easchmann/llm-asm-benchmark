.section .text
.align 16
.globl gemm
.type gemm, @function

gemm:
    # rdi = ni, rsi = nj, rdx = nk
    # rcx = alpha (double), r8 = beta (double)
    # r9 = C, [rsp+8] = A, [rsp+16] = B
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r15       # ni
    movq %rsi, %r14       # nj
    movq %rdx, %r13       # nk
    movq %r9, %r12        # C
    movq 16(%rbp), %r11   # A
    movq 24(%rbp), %r10   # B

    # Broadcast alpha to ymm0
    vmovsd (%rcx), %xmm0
    vbroadcastsd %xmm0, %ymm0

    # Broadcast beta to ymm1
    vmovsd (%r8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    xorq %rax, %rax       # i = 0
.loop_i:
    cmpq %r15, %rax
    jge .end_i

    xorq %rbx, %rbx       # k = 0
    leaq (%r12,%rax,8), %r8   # C_row_base = C + i*nj
    leaq (%r11,%rax,8), %r9   # A_row_base = A + i*nk
    imulq %r13, %rax
    leaq (%r11,%rax,8), %r9   # Correct: A + i*nk
    imulq %r14, %rax
    leaq (%r12,%rax,8), %r8   # Correct: C + i*nj
    # Recompute i index for outer loop
    movq %rax, %rbp       # save i*nj or i*nk? Need i loop counter.
    # Better: use separate counter
    movq %r15, %rbp       # dummy, restore later
    # Let's restart loop structure with rbp as i
    jmp .init_i_loop

.align 16
.init_i_loop:
    xorq %rbp, %rbp       # i = 0
.loop_i_main:
    cmpq %r15, %rbp
    jge .end_i_main

    # C_row = C + i * nj
    leaq (%r12,%rbp,8), %r8
    imulq %r14, %rbp
    leaq (%r12,%rbp,8), %r8
    # A_row = A + i * nk
    imulq %r13, %rbp
    leaq (%r11,%rbp,8), %r9
    # Restore i
    movq %rbp, %rax
    cqto
    divq %r14             # rax = i, rdx = 0 (since i*nj / nj = i)
    # Actually div is slow. Use separate register for i.
    # Use rbp for i.
    # r8 = C + i*nj, r9 = A + i*nk
    # Compute r8, r9 without div:
    # r8 = C + rbp * nj
    # r9 = A + rbp * nk
    leaq (%r12,%rbp,8), %r8
    imulq %r14, %rbp
    leaq (%r12,%rbp,8), %r8  # Wrong, rbp modified.
    
    # Use rsi for i (saved nj earlier? no rsi=nj)
    # Registers: r15=ni, r14=nj, r13=nk, r12=C, r11=A, r10=B
    # Free: rax, rcx, rdx, rbx, rbp, r8, r9, r10, r11, r12, r13, r14, r15
    # r10=B, r11=A, r12=C
    # Use rbx for i
    
    jmp .restart

.align 16
.restart:
    xorq %rbx, %rbx       # i = 0
.loop_i_clean:
    cmpq %r15, %rbx
    jge .end_i_clean

    # C_row = C + i * nj
    leaq (%r12,%rbx,8), %r8
    imulq %r14, %rbx
    leaq (%r12,%rbx,8), %r8
    # A_row = A + i * nk
    imulq %r13, %rbx
    leaq (%r11,%rbx,8), %r9
    # Restore i in rbx
    movq %rbx, %rax
    cqto
    divq %r14             # rax = i
    movq %rax, %rbx
    # This div per row is expensive. 
    # Better: maintain pointers with addition.
    # But nj, nk not compile time constant.
    # Use lea with scaled index: leaq (%r12, %rbx, 8) -> C + i*8? No, C + i*nj*8.
    # We need i * nj. Since nj in r14, use imul.
    # imul %r14, %rbx -> rbx = i * nj. Then leaq (%r12, %rbx, 8).
    # But then rbx is lost. Copy i to rax first.
    
    jmp .final_structure

.align 16
.final_structure:
    xorq %rbp, %rbp       # i = 0
.loop_i_opt:
    cmpq %r15, %rbp
    jge .end_i_opt

    movq %rbp, %rax       # copy i
    imulq %r14, %rax      # rax = i * nj
    leaq (%r12,%rax,8), %r8   # C_row = C + i*nj*8
    movq %rbp, %rax
    imulq %r13, %rax      # rax = i * nk
    leaq (%r11,%rax,8), %r9   # A_row = A + i*nk*8

    # Scale C_row by beta
    xorq %rcx, %rcx       # j = 0
.loop_j_scale:
    cmpq %r14, %rcx
    jge .end_j_scale
    vmovsd (%r8,%rcx,8), %xmm2
    vmulsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, (%r8,%rcx,8)
    incq %rcx
    jmp .loop_j_scale
.end_j_scale:

    xorq %rsi, %rsi       # k = 0
.loop_k:
    cmpq %r13, %rsi
    jge .end_k

    # Load A[i,k]
    vmovsd (%r9,%rsi,8), %xmm2
    vbroadcastsd %xmm2, %ymm2

    # Inner loop over j (vectorized by 4)
    xorq %rcx, %rcx       # j = 0
.loop_j_vec:
    leaq (%r14), %rdx
    subq %rcx, %rdx       # rdx = nj - j
    cmpq $4, %rdx
    jl .loop_j_scalar

    # Vector load B[k, j:j+4]
    vmovupd (%r10,%rsi,8), %ymm3   # B + k*nj + j? Wait. B is nk x nj. Row k, col j.
    # B[k,j] = B + k*nj + j. Stride nj.
    # We are iterating k outer, j inner. So for fixed k, we scan j.
    # B_row_k = B + k * nj.
    # We need B_row_k_base.
    
    # Compute B_row_k = B + k * nj
    movq %rsi, %rax
    imulq %r14, %rax
    leaq (%r10,%rax,8), %rdx   # B_row_k
    
    vmovupd (%rdx,%rcx,8), %ymm3
    vfmadd231pd %ymm0, %ymm2, %ymm3   # ymm3 = alpha * A_ik * B_kj + B_kj
    vmovupd %ymm3, (%r8,%rcx,8)       # Store to C_row
    addq $4, %rcx
    jmp .loop_j_vec

.loop_j_scalar:
    cmpq %r14, %rcx
    jge .end_j_vec
    vmovsd (%r10,%rsi,8), %xmm3   # B[k, j] - WRONG ADDRESSING
    # Need B[k*nj + j]
    # We have B_row_k in %rdx from above? Not in scalar path.
    movq %rsi, %rax
    imulq %r14, %rax
    leaq (%r10,%rax,8), %rdx
    vmovsd (%rdx,%rcx,8), %xmm3
    vmulsd %xmm0, %xmm2, %xmm4    # alpha * A_ik
    vfmadd231sd %xmm4, %xmm3, (%r8,%rcx,8) # C[j] += alpha*A_ik*B[k,j]
    incq %rcx
    jmp .loop_j_scalar
.end_j_vec:

    incq %rsi
    jmp .loop_k
.end_k:

    incq %rbp
    jmp .loop_i_opt
.end_i_opt:

.end_i_clean:
.end_i_main:
.end_i:

    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size gemm, .-gemm
