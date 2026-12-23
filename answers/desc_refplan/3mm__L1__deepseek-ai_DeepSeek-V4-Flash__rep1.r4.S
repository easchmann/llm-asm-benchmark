.globl mm3
.text

mm3:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp

    // Save original stack-argument bases before pushes
    // Original at rsp+8..+48, after 6 pushes + sub = rsp+56..+96
    movq %rdi, %r12      // ni
    movq %rsi, %r13      // nj
    movq %rdx, %r14      // nk
    movq %rcx, %r15      // nl
    movq %r8, %rbp       // nm
    movq %r9, %rbx       // E

    // =========== Product 1: E = A*B ===========
    movq 56(%rsp), %r8   // A
    movq 64(%rsp), %r9   // B

    // Zero E (ni*nj)
    movq %r12, %rax
    imulq %r13, %rax
    shlq $3, %rax
    leaq (%rbx,%rax), %rdi
    vxorpd %ymm0, %ymm0, %ymm0
    movq %rbx, %rsi
L_zero1:
    cmpq %rdi, %rsi
    jae L_zero1_done
    leaq 32(%rsi), %rax
    cmpq %rax, %rdi
    jb  L_zero1_scalar
    vmovupd %ymm0, (%rsi)
    addq $32, %rsi
    jmp L_zero1
L_zero1_scalar:
    movq $0, (%rsi)
    addq $8, %rsi
    jmp L_zero1
L_zero1_done:

    // i loop E
    xorl %r10d, %r10d
L_row1:
    cmpq %r12, %r10
    jge L_row1_done

    // E row = rbx + i*nj*8
    movq %r10, %rax
    imulq %r13, %rax
    leaq (%rbx,%rax,8), %r11

    // A row = r8 + i*nk*8
    movq %r10, %rax
    imulq %r14, %rax
    leaq (%r8,%rax,8), %rcx

    // k loop
    xorl %edx, %edx
L_k1:
    cmpq %r14, %rdx
    jge L_k1_done

    vbroadcastsd (%rcx,%rdx,8), %ymm0

    movq %r13, %rax
    andq $-4, %rax
    xorl %edi, %edi
L_vec1:
    cmpq %rax, %rdi
    jge L_tail1
    vmovupd (%r11,%rdi,8), %ymm1
    vmovupd (%r9,%rdi,8), %ymm2
    vfmadd231pd %ymm0, %ymm2, %ymm1
    vmovupd %ymm1, (%r11,%rdi,8)
    addq $4, %rdi
    jmp L_vec1

L_tail1:
    cmpq %r13, %rdi
    jge L_next1
    vmovsd (%r11,%rdi,8), %xmm1
    vmovsd (%r9,%rdi,8), %xmm2
    vmovsd (%rcx,%rdx,8), %xmm3
    vmulsd %xmm3, %xmm2, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    vmovsd %xmm1, (%r11,%rdi,8)
    incq %rdi
    jmp L_tail1

L_next1:
    incq %rdx
    jmp L_k1

L_k1_done:
    incq %r10
    jmp L_row1
L_row1_done:

    // =========== Product 2: F = C*D ===========
    movq 72(%rsp), %rsi   // F
    movq 80(%rsp), %rdi   // C
    movq 88(%rsp), %rax   // D

    movq %rsi, %r8        // F
    movq %rdi, %r9        // C
    movq %rax, %r11       // D

    // Zero F (nj*nl)
    movq %r13, %rax
    imulq %r15, %rax
    shlq $3, %rax
    leaq (%r8,%rax), %rdi
    vxorpd %ymm0, %ymm0, %ymm0
    movq %r8, %rsi
L_zero2:
    cmpq %rdi, %rsi
    jae L_zero2_done
    leaq 32(%rsi), %rax
    cmpq %rax, %rdi
    jb  L_zero2_scalar
    vmovupd %ymm0, (%rsi)
    addq $32, %rsi
    jmp L_zero2
L_zero2_scalar:
    movq $0, (%rsi)
    addq $8, %rsi
    jmp L_zero2
L_zero2_done:

    xorl %r10d, %r10d
L_row2:
    cmpq %r13, %r10
    jge L_row2_done

    // F row = r8 + i*nl*8
    movq %r10, %rax
    imulq %r15, %rax
    leaq (%r8,%rax,8), %rsi

    // C row = r9 + i*nm*8
    movq %r10, %rax
    imulq %rbp, %rax
    leaq (%r9,%rax,8), %rcx

    xorl %edx, %edx
L_k2:
    cmpq %rbp, %rdx
    jge L_k2_done

    vbroadcastsd (%rcx,%rdx,8), %ymm0

    movq %r15, %rax
    andq $-4, %rax
    xorl %edi, %edi
L_vec2:
    cmpq %rax, %rdi
    jge L_tail2
    vmovupd (%rsi,%rdi,8), %ymm1
    vmovupd (%r11,%rdi,8), %ymm2
    vfmadd231pd %ymm0, %ymm2, %ymm1
    vmovupd %ymm1, (%rsi,%rdi,8)
    addq $4, %rdi
    jmp L_vec2

L_tail2:
    cmpq %r15, %rdi
    jge L_next2
    vmovsd (%rsi,%rdi,8), %xmm1
    vmovsd (%r11,%rdi,8), %xmm2
    vmovsd (%rcx,%rdx,8), %xmm3
    vmulsd %xmm3, %xmm2, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    vmovsd %xmm1, (%rsi,%rdi,8)
    incq %rdi
    jmp L_tail2

L_next2:
    incq %rdx
    jmp L_k2

L_k2_done:
    incq %r10
    jmp L_row2
L_row2_done:

    // =========== Product 3: G = E*F ===========
    movq 96(%rsp), %rsi   // G
    movq %r8, %rdi        // F base
    movq %rbx, %rax       // E base

    movq %rsi, %r8        // G
    movq %rdi, %r9        // F
    movq %rax, %r11       // E

    // Zero G (ni*nl)
    movq %r12, %rax
    imulq %r15, %rax
    shlq $3, %rax
    leaq (%r8,%rax), %rdi
    vxorpd %ymm0, %ymm0, %ymm0
    movq %r8, %rsi
L_zero3:
    cmpq %rdi, %rsi
    jae L_zero3_done
    leaq 32(%rsi), %rax
    cmpq %rax, %rdi
    jb  L_zero3_scalar
    vmovupd %ymm0, (%rsi)
    addq $32, %rsi
    jmp L_zero3
L_zero3_scalar:
    movq $0, (%rsi)
    addq $8, %rsi
    jmp L_zero3
L_zero3_done:

    xorl %r10d, %r10d
L_row3:
    cmpq %r12, %r10
    jge L_row3_done

    // G row = r8 + i*nl*8
    movq %r10, %rax
    imulq %r15, %rax
    leaq (%r8,%rax,8), %rsi

    // E row = r11 + i*nj*8
    movq %r10, %rax
    imulq %r13, %rax
    leaq (%r11,%rax,8), %rcx

    xorl %edx, %edx
L_k3:
    cmpq %r13, %rdx
    jge L_k3_done

    vbroadcastsd (%rcx,%rdx,8), %ymm0

    movq %r15, %rax
    andq $-4, %rax
    xorl %edi, %edi
L_vec3:
    cmpq %rax, %rdi
    jge L_tail3
    vmovupd (%rsi,%rdi,8), %ymm1
    vmovupd (%r9,%rdi,8), %ymm2
    vfmadd231pd %ymm0, %ymm2, %ymm1
    vmovupd %ymm1, (%rsi,%rdi,8)
    addq $4, %rdi
    jmp L_vec3

L_tail3:
    cmpq %r15, %rdi
    jge L_next3
    vmovsd (%rsi,%rdi,8), %xmm1
    vmovsd (%r9,%rdi,8), %xmm2
    vmovsd (%rcx,%rdx,8), %xmm3
    vmulsd %xmm3, %xmm2, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    vmovsd %xmm1, (%rsi,%rdi,8)
    incq %rdi
    jmp L_tail3

L_next3:
    incq %rdx
    jmp L_k3

L_k3_done:
    incq %r10
    jmp L_row3
L_row3_done:

    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    vzeroupper
    ret
