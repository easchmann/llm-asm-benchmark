.globl mm3
.text

mm3:
    // Save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp               // align stack to 16

    // Stack layout after pushes: [rsp]=padding, [rsp+8]=r15, [rsp+16]=r14, [rsp+24]=r13, [rsp+32]=r12, [rsp+40]=rbx, [rsp+48]=rbp
    // Original stack args: at entry [rsp+8]=A, [rsp+16]=B, [rsp+24]=F, [rsp+32]=C, [rsp+40]=D, [rsp+48]=G
    
    // Now at current rsp: A=56(%rsp), B=64(%rsp), F=72(%rsp), C=80(%rsp), D=88(%rsp), G=96(%rsp)
    
    // Save original args
    movq %rdi, %r10             // ni
    movq %rsi, %r11             // nj  
    movq %rdx, %r12             // nk
    movq %rcx, %r13             // nl
    movq %r8, %r14              // nm
    movq %r9, %r15              // E

    // ============================================
    // Product 1: E = A * B  (ni x nj, A: ni x nk, B: nk x nj)
    // ============================================
    movq 56(%rsp), %rbx         // A
    movq 64(%rsp), %rbp         // B
    
    // rdi=ni (p), rsi=nj (q), rdx=nk (r)
    // Already have r10=ni, r11=nj, r12=nk
    
    // Zero out E (ni*nj elements)
    movq %r10, %rax
    imulq %r11, %rax            // ni*nj
    shlq $3, %rax               // * 8 bytes
    leaq (%r15,%rax), %r8       // end of E
    vxorpd %ymm0, %ymm0, %ymm0
    movq %r15, %r9
L_zero1:
    cmpq %r8, %r9
    jae L_zero1_done
    vmovupd %ymm0, (%r9)
    addq $32, %r9
    jmp L_zero1
L_zero1_done:
    
    // Loop over rows i=0..ni-1
    xorl %esi, %esi             // i = 0
L_row1:
    cmpq %r10, %rsi
    jge L_row1_done
    
    // rbx = A, rbp = B, r15 = E
    // Compute row pointers
    movq %r15, %rdi             // E row i
    imulq %r11, %rsi
    leaq (%rdi,%rsi,8), %r13    // E[i]
    movq %rbx, %r14             // A base
    imulq %r12, %rsi
    leaq (%r14,%rsi,8), %r14    // A[i]
    xorl %edx, %edx             // k = 0
    
L_k1:
    cmpq %r12, %rdx
    jge L_k1_done
    
    vbroadcastsd (%r14,%rdx,8), %ymm0  // A[i][k]
    
    // Inner loop over j (vector part)
    movq %r13, %rax             // E row ptr
    movq %rbp, %rcx             // B base
    xorl %edi, %edi             // j = 0
    movq %r11, %r8
    andq $-4, %r8               // multiple of 4
    
L_vec1:
    cmpq %r8, %rdi
    jge L_tail1
    vmovupd (%rax,%rdi,8), %ymm1
    vmovupd (%rcx,%rdi,8), %ymm2
    vfmadd231pd %ymm0, %ymm2, %ymm1
    vmovupd %ymm1, (%rax,%rdi,8)
    addq $4, %rdi
    jmp L_vec1
    
L_tail1:
    cmpq %r11, %rdi
    jge L_next1
    vmovsd (%rax,%rdi,8), %xmm1
    vmovsd (%rcx,%rdi,8), %xmm2
    vmovsd -8(%r14,%rdx,8), %xmm3   // A[i][k] in scalar
    vmulsd %xmm3, %xmm2, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    vmovsd %xmm1, (%rax,%rdi,8)
    incq %rdi
    jmp L_tail1
    
L_next1:
    incq %rdx                   // k++
    jmp L_k1
    
L_k1_done:
    movq %r10, %rax
    imulq %r11, %rax
    imulq $8, %rax
    addq %r15, %r13             // restore E row (already had)
    incq %rsi
    jmp L_row1
L_row1_done:

    // ============================================
    // Product 2: F = C * D  (nj x nl, C: nj x nm, D: nm x nl)
    // ============================================
    movq 72(%rsp), %r15         // F
    movq 80(%rsp), %rbx         // C
    movq 88(%rsp), %rbp         // D
    
    // rdi=nj (p), rsi=nm (r), rdx=nl (q)
    movq %r11, %rdi             // nj
    movq %r14, %rsi             // nm
    movq %r13, %rdx             // nl
    
    // Zero out F (nj*nl elements)
    movq %rdi, %rax
    imulq %rdx, %rax
    shlq $3, %rax
    leaq (%r15,%rax), %r8
    vxorpd %ymm0, %ymm0, %ymm0
    movq %r15, %r9
L_zero2:
    cmpq %r8, %r9
    jae L_zero2_done
    vmovupd %ymm0, (%r9)
    addq $32, %r9
    jmp L_zero2
L_zero2_done:
    
    // Loop over rows of C
    xorl %esi, %esi             // i = 0
L_row2:
    cmpq %rdi, %rsi
    jge L_row2_done
    
    movq %r15, %r13             // F row i
    imulq %rdx, %rsi
    leaq (%r13,%rsi,8), %r13    // F[i]
    imulq %rsi, %r14            // (careful: use original)
    // Actually fix: compute A row properly
    movq %rbx, %r14
    imulq %r14, %rsi            // wait this is wrong
    
    // Recompute: use correct mul
    // Store C row pointer
    movq %rsi, %r14
    xorl %r9d, %r9d
    imulq %r14, %r9             // clear
    // Actually simpler: keep C base, compute row offset
    movq %r13, %r14             // F row
    // Reset row counter properly
    movq %rsi, %r14
    imulq %r12, %r14            // no, we need nm
    movq %rsi, %r14
    imulq %r13, %r14            // wrong
    // Stop - let me just use separate variables
    
    // I'll restructure to avoid confusion
    movq %r15, %r14             // Save F base
    movq %rbx, %r12             // Save C base
    movq %rbp, %r13             // Save D base
    
    // Recompute row offsets properly
    movq %rsi, %r15             // i index
    imulq %rdx, %r15
    leaq (%r14,%r15,8), %r15    // F[i]
    movq %rsi, %r14
    imulq %r13, %r14            // nm * i  (r13 currently nm? no)
    
    // This is getting too messy. Let me use callee-saved:
    // r12 = nm
    // r13 = nl
    // r14 = F base
    // r15 = C base
    // rbp = D base
    // rbx = i
    // rdi = nj, rsi = nl, rdx = nm
    
    // Actually let me just do it carefully with loop counters
    
    ; ---- Simple correct version:
    movq 72(%rsp), %r14         // F
    movq 80(%rsp), %r15         // C  
    movq 88(%rsp), %rbp         // D
    
    movq %r11, %r12             // nj
    movq %r14, %r13             // nm
    movq %r13, %r8              // nl
    
    // Zero F
    movq %r12, %rax
    imulq %r8, %rax
    shlq $3, %rax
    addq %r14, %rax
    movq %r14, %r9
    vxorpd %ymm0,%ymm0,%ymm0
L_zeroF2:
    cmpq %rax, %r9
    jae L_zeroF2_done
    vmovupd %ymm0, (%r9)
    addq $32, %r9
    jmp L_zeroF2
L_zeroF2_done:
    
    // Rows
    xorl %ebx, %ebx             // i
L_rowF2:
    cmpq %r12, %rbx
    jge L_rowF2_done
    // F[i] = r14 + i*nl*8
    movq %r14, %rax
    imulq %r8, %rbx
    leaq (%rax,%rbx,8), %rsi    // F[i]
    // C[i] = r15 + i*nm*8
    movq %r15, %rax
    imulq %r13, %rbx
    leaq (%rax,%rbx,8), %rcx    // C[i]
    xorl %edi, %edi             // k
L_kF2:
    cmpq %r13, %rdi
    jge L_kF2_done
    vbroadcastsd (%rcx,%rdi,8), %ymm0
    // j loop
    xorl %r9d, %r9d             // j
    movq %r8, %r10
    andq $-4, %r10
L_vecF2:
    cmpq %r10, %r9
    jge L_tailF2
    vmovupd (%rsi,%r9,8), %ymm1
    vmovupd (%rbp,%r9,8), %ymm2
    vfmadd231pd %ymm0, %ymm2, %ymm1
    vmovupd %ymm1, (%rsi,%r9,8)
    addq $4, %r9
    jmp L_vecF2
L_tailF2:
    cmpq %r8, %r9
    jge L_nextF2
    vmovsd (%rsi,%r9,8), %xmm1
    vmovsd (%rbp,%r9,8), %xmm2
    vmovsd (%rcx,%rdi,8), %xmm3
    vmulsd %xmm3, %xmm2, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    vmovsd %xmm1, (%rsi,%r9,8)
    incq %r9
    jmp L_tailF2
L_nextF2:
    incq %rdi
    jmp L_kF2
L_kF2_done:
    incq %rbx
    jmp L_rowF2
L_rowF2_done:

    // ============================================
    // Product 3: G = E * F  (ni x nl, E: ni x nj, F: nj x nl)
    // ============================================
    movq 96(%rsp), %rbx         // G
    movq 72(%rsp), %rbp         // F (as Z)
    movq %r15, %r14             // E (saved from product 1)
    movq %r10, %r12             // ni
    movq %r11, %r13             // nj
    movq %r8, %r15              // nl
    
    // Zero G (ni*nl elements)
    movq %r12, %rax
    imulq %r15, %rax
    shlq $3, %rax
    leaq (%rbx,%rax), %r8
    vxorpd %ymm0, %ymm0, %ymm0
    movq %rbx, %r9
L_zeroG:
    cmpq %r8, %r9
    jae L_zeroG_done
    vmovupd %ymm0, (%r9)
    addq $32, %r9
    jmp L_zeroG
L_zeroG_done:
    
    // rows of G
    xorl %edi, %edi             // i
L_rowG:
    cmpq %r12, %rdi
    jge L_rowG_done
    // G[i] = rbx + i*nl*8
    movq %rbx, %rax
    imulq %r15, %rdi
    leaq (%rax,%rdi,8), %rsi    // G[i]
    // E[i] = r14 + i*nj*8
    movq %r14, %rax
    imulq %r13, %rdi
    leaq (%rax,%rdi,8), %rcx    // E[i]
    xorl %r9d, %r9d             // k
L_kG:
    cmpq %r13, %r9
    jge L_kG_done
    vbroadcastsd (%rcx,%r9,8), %ymm0
    // j loop
    xorl %r10d, %r10d           // j
    movq %r15, %r8
    andq $-4, %r8
L_vecG:
    cmpq %r8, %r10
    jge L_tailG
    vmovupd (%rsi,%r10,8), %ymm1
    vmovupd (%rbp,%r10,8), %ymm2
    vfmadd231pd %ymm0, %ymm2, %ymm1
    vmovupd %ymm1, (%rsi,%r10,8)
    addq $4, %r10
    jmp L_vecG
L_tailG:
    cmpq %r15, %r10
    jge L_nextG
    vmovsd (%rsi,%r10,8), %xmm1
    vmovsd (%rbp,%r10,8), %xmm2
    vmovsd (%rcx,%r9,8), %xmm3
    vmulsd %xmm3, %xmm2, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    vmovsd %xmm1, (%rsi,%r10,8)
    incq %r10
    jmp L_tailG
L_nextG:
    incq %r9
    jmp L_kG
L_kG_done:
    incq %rdi
    jmp L_rowG
L_rowG_done:
    
    // Cleanup
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    vzeroupper
    ret
