.section .text
.globl mm3

mm3:
    # Save callee-saved registers
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Save nl (passed in rcx) before we clobber rcx with loop counters
    mov %rcx, %r12
    
    # Arguments at entry:
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl (now in r12), r8 = nm, r9 = E
    # Stack args (at offsets after 5 pushes): A(48), B(56), F(64), C(72), D(80), G(88)
    
    # ============================================================
    # Step 1: E = A * B  (ni x nk multiplied by nk x nj -> ni x nj)
    # ============================================================
    mov 48(%rsp), %r13    # r13 = pointer to A
    mov 56(%rsp), %r14    # r14 = pointer to B
    # r9 = E (already in r9)
    # rdi = ni (rows), rsi = nj (cols), rdx = nk (inner dimension)
    
    xor %r10, %r10        # i = 0
.L_mm1_i:
    cmp %rdi, %r10
    jge .L_mm1_done
    
    xor %r11, %r11        # j = 0
.L_mm1_j:
    cmp %rsi, %r11
    jge .L_mm1_j_done
    
    xorpd %xmm0, %xmm0    # accumulator = 0.0
    xor %rcx, %rcx        # k = 0
    
.L_mm1_k:
    cmp %rdx, %rcx
    jge .L_mm1_k_done
    
    # Load A[i*nk + k]
    mov %r10, %rax
    imul %rdx, %rax
    add %rcx, %rax
    movsd (%r13, %rax, 8), %xmm1
    
    # Load B[k*nj + j]
    mov %rcx, %rax
    imul %rsi, %rax
    add %r11, %rax
    movsd (%r14, %rax, 8), %xmm2
    
    # Accumulate A[i,k] * B[k,j]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rcx
    jmp .L_mm1_k
    
.L_mm1_k_done:
    # Store E[i*nj + j]
    mov %r10, %rax
    imul %rsi, %rax
    add %r11, %rax
    movsd %xmm0, (%r9, %rax, 8)
    
    inc %r11
    jmp .L_mm1_j
    
.L_mm1_j_done:
    inc %r10
    jmp .L_mm1_i
    
.L_mm1_done:
    # ============================================================
    # Step 2: F = C * D  (nj x nm multiplied by nm x nl -> nj x nl)
    # ============================================================
    mov 64(%rsp), %r13    # r13 = pointer to F
    mov 72(%rsp), %r14    # r14 = pointer to C
    mov 80(%rsp), %r15    # r15 = pointer to D
    # rsi = nj (rows), r8 = nm (inner), r12 = nl (cols)
    
    xor %r10, %r10        # i = 0
.L_mm2_i:
    cmp %rsi, %r10
    jge .L_mm2_done
    
    xor %r11, %r11        # j = 0
.L_mm2_j:
    cmp %r12, %r11
    jge .L_mm2_j_done
    
    xorpd %xmm0, %xmm0    # accumulator = 0.0
    xor %rcx, %rcx        # k = 0
    
.L_mm2_k:
    cmp %r8, %rcx
    jge .L_mm2_k_done
    
    # Load C[i*nm + k]
    mov %r10, %rax
    imul %r8, %rax
    add %rcx, %rax
    movsd (%r14, %rax, 8), %xmm1
    
    # Load D[k*nl + j]
    mov %rcx, %rax
    imul %r12, %rax
    add %r11, %rax
    movsd (%r15, %rax, 8), %xmm2
    
    # Accumulate C[i,k] * D[k,j]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rcx
    jmp .L_mm2_k
    
.L_mm2_k_done:
    # Store F[i*nl + j]
    mov %r10, %rax
    imul %r12, %rax
    add %r11, %rax
    movsd %xmm0, (%r13, %rax, 8)
    
    inc %r11
    jmp .L_mm2_j
    
.L_mm2_j_done:
    inc %r10
    jmp .L_mm2_i
    
.L_mm2_done:
    # ============================================================
    # Step 3: G = E * F  (ni x nj multiplied by nj x nl -> ni x nl)
    # ============================================================
    mov 64(%rsp), %r14    # r14 = pointer to F
    mov 88(%rsp), %r15    # r15 = pointer to G
    # r9 = E, rdi = ni (rows), rsi = nj (inner), r12 = nl (cols)
    
    xor %r10, %r10        # i = 0
.L_mm3_i:
    cmp %rdi, %r10
    jge .L_mm3_done
    
    xor %r11, %r11        # j = 0
.L_mm3_j:
    cmp %r12, %r11
    jge .L_mm3_j_done
    
    xorpd %xmm0, %xmm0    # accumulator = 0.0
    xor %rcx, %rcx        # k = 0
    
.L_mm3_k:
    cmp %rsi, %rcx
    jge .L_mm3_k_done
    
    # Load E[i*nj + k]
    mov %r10, %rax
    imul %rsi, %rax
    add %rcx, %rax
    movsd (%r9, %rax, 8), %xmm1
    
    # Load F[k*nl + j]
    mov %rcx, %rax
    imul %r12, %rax
    add %r11, %rax
    movsd (%r14, %rax, 8), %xmm2
    
    # Accumulate E[i,k] * F[k,j]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rcx
    jmp .L_mm3_k
    
.L_mm3_k_done:
    # Store G[i*nl + j]
    mov %r10, %rax
    imul %r12, %rax
    add %r11, %rax
    movsd %xmm0, (%r15, %rax, 8)
    
    inc %r11
    jmp .L_mm3_j
    
.L_mm3_j_done:
    inc %r10
    jmp .L_mm3_i
    
.L_mm3_done:
    # Restore callee-saved registers
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
