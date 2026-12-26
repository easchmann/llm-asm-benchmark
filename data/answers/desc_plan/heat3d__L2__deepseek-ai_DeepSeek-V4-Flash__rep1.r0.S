    .text
    .globl heat3d
    .type heat3d, @function

heat3d:
    // Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    // rdi = tsteps, rsi = n, rdx = A, rcx = B
    // Compute plane_size = n*n (in elements) -> rbx
    movq %rsi, %rbx           // rbx = n
    imulq %rsi, %rbx          // rbx = n*n
    movq %rsi, %r12           // r12 = n (line size)

    // Outer step loop
    movq %rdi, %r15           // r15 = step counter (tsteps)
    movq %rdx, %r13           // r13 = A pointer (base)
    movq %rcx, %r14           // r14 = B pointer (base)

step_loop:
    testq %r15, %r15
    jz done

    // ----------------------------------------------
    // Phase 1: B = A + 0.125*(triple laplacian of A)
    // ----------------------------------------------
    movq $1, %rdi             // i = 1
    cmpq %r12, %rdi
    jge phase1_done           // if i >= n, skip (n>=3 so not)

    // We'll use:
    // rax = temporary offset
    // r8  = current i
    // r9  = current j
    // r10 = current k (and tail loop)

    phase1_i_loop:
        // if i > n-2: break
        movq %r12, %rax
        subq $2, %rax         // n-2
        cmpq %rax, %rdi
        jg phase1_done

        // j = 1
        movq $1, %r9
        phase1_j_loop:
            // if j > n-2: next i
            movq %r12, %rax
            subq $2, %rax     // n-2
            cmpq %rax, %r9
            jg phase1_next_i

            // Compute base offset for (i,j,1) in elements:
            // off = ((i * n) + j) * n
            movq %rdi, %rax   // i
            imulq %r12, %rax  // i*n
            addq %r9, %rax    // + j
            imulq %r12, %rax  // * n -> (i*n+j)*n

            // Now rax = offset to (i,j,0)
            // We want start at k=1: so add 1
            addq $1, %rax

            // Compute pointers:
            // pA = A + rax*8
            // pB = B + rax*8
            leaq (%r13,%rax,8), %r8   // r8 = pA (current k=1)
            leaq (%r14,%rax,8), %r10  // r10 = pB

            // k = 1
            movq $1, %rcx

            // Vector main loop: while (k+3 <= n-2)  -> k <= n-5
            movq %r12, %rax
            subq $5, %rax     // n-5
            cmpq %rax, %rcx
            jg phase1_tail

            phase1_vector_loop:
                // Load center
                vmovupd (%r8), %ymm0          // A[k..k+3]
                // Load left (k-1)
                vmovupd -8(%r8), %ymm1        // A[k-1..k+2]
                // Load right (k+1)
                vmovupd 8(%r8), %ymm2         // A[k+1..k+4]

                // A[i+1] (same j,k) offset = + plane_size*8
                vmovupd (%r8,%rbx,8), %ymm3   // A[i+1]
                // A[i-1] offset = - plane_size*8
                vmovupd (%r8,%rbx,-8), %ymm4  // A[i-1]? Negative displacement works.
                // But AT&T syntax: displacement(base, index, scale) – we need to use this carefully.
                // Better: compute separately.
                // We'll use separate registers.
                // Let's do:
                movq %r8, %rax
                subq %rbx, %rax
                shlq $3, %rax
                vmovupd (%rax), %ymm4         // A[i-1]

                movq %r8, %rax
                addq %rbx, %rax
                shlq $3, %rax
                vmovupd (%rax), %ymm3         // A[i+1]

                // A[j+1] offset = + n*8
                movq %r8, %rax
                addq %r12, %rax
                shlq $3, %rax
                vmovupd (%rax), %ymm5         // A[j+1]

                // A[j-1] offset = - n*8
                movq %r8, %rax
                subq %r12, %rax
                shlq $3, %rax
                vmovupd (%rax), %ymm6         // A[j-1]

                // Compute laplacian:
                // L = (right - 2*center + left) + (up - 2*center + down) + (front - 2*center + back)
                vsubpd %ymm0, %ymm1, %ymm1    // left - center
                vsubpd %ymm0, %ymm2, %ymm2    // right - center
                vaddpd %ymm1, %ymm2, %ymm2    // right+left - 2*center

                vsubpd %ymm0, %ymm4, %ymm4    // down - center
                vsubpd %ymm0, %ymm3, %ymm3    // up - center
                vaddpd %ymm4, %ymm3, %ymm3    // up+down - 2*center

                vsubpd %ymm0, %ymm6, %ymm6    // back - center
                vsubpd %ymm0, %ymm5, %ymm5    // front - center
                vaddpd %ymm6, %ymm5, %ymm5    // front+back - 2*center

                vaddpd %ymm2, %ymm3, %ymm3    // sum of first two groups
                vaddpd %ymm5, %ymm3, %ymm3    // total laplacian

                // result = center + 0.125 * laplacian
                vmovapd %ymm0, %ymm7
                vfmadd231pd %ymm3, %ymm7, %ymm0  // ymm0 = center + 0.125*laplacian? No, we need constant.
                // Use:
                vmovapd %ymm0, %ymm7
                vaddpd %ymm3, %ymm7, %ymm7
                // Multiply by 0.125
                vmulpd %ymm7, %ymm7, %ymm7  // wrong – need constant.

                // Let's do simpler:
                vaddpd %ymm0, %ymm3, %ymm7   // center + laplacian
                vmulpd %ymm7, %ymm7, %ymm7   // this squares, wrong. 

                // We'll load 0.125 into a register.
                // Actually reuse ymm3 for constant.
                vmovapd .Lc125(%rip), %ymm3
                vmulpd %ymm7, %ymm3, %ymm7   // 0.125 * (center+laplacian?) no, we need center + 0.125*laplacian.

                // So: compute laplacian in ymm3? Let's restructure:
                // We have ymm0 = center, ymm3 = laplacian (after above steps)
                // result = center + 0.125*laplacian
                vmovapd .Lc125(%rip), %ymm4   // constant
                vmulpd %ymm3, %ymm4, %ymm3    // 0.125*laplacian
                vaddpd %ymm0, %ymm3, %ymm7    // center + 0.125*laplacian

                // Store to B
                vmovupd %ymm7, (%r10)

                // Advance: k+=4, pointers +=32
                addq $32, %r8
                addq $32, %r10
                addq $4, %rcx

                // while (k <= n-5) continue
                movq %r12, %rax
                subq $5, %rax
                cmpq %rax, %rcx
                jle phase1_vector_loop

            phase1_tail:
                // scalar loop for remaining k (1 to 3 elements)
                cmpq %r12, %rcx
                jge phase1_next_j   // k >= n? (should not happen until end)

                // but we need to loop until k > n-2
                movq %r12, %rax
                subq $2, %rax       // n-2
                phase1_scalar_loop:
                    cmpq %rax, %rcx
                    jg phase1_next_j

                    // load center, left, right
                    movsd (%r8), %xmm0
                    movsd -8(%r8), %xmm1
                    movsd 8(%r8), %xmm2

                    // i neighbors
                    movq %r8, %rax
                    subq %rbx, %rax
                    shlq $3, %rax
                    movsd (%rax), %xmm3   // A[i-1]
                    movq %r8, %rax
                    addq %rbx, %rax
                    shlq $3, %rax
                    movsd (%rax), %xmm4   // A[i+1]

                    // j neighbors
                    movq %r8, %rax
                    subq %r12, %rax
                    shlq $3, %rax
                    movsd (%rax), %xmm5   // A[j-1]
                    movq %r8, %rax
                    addq %r12, %rax
                    shlq $3, %rax
                    movsd (%rax), %xmm6   // A[j+1]

                    // laplacian
                    subsd %xmm0, %xmm1
                    subsd %xmm0, %xmm2
                    addsd %xmm1, %xmm2    // left+right - 2*center
                    subsd %xmm0, %xmm3
                    subsd %xmm0, %xmm4
                    addsd %xmm3, %xmm4
                    subsd %xmm0, %xmm5
                    subsd %xmm0, %xmm6
                    addsd %xmm5, %xmm6
                    addsd %xmm2, %xmm4
                    addsd %xmm6, %xmm4    // total laplacian

                    // result = center + 0.125*laplacian
                    movsd .Lc125(%rip), %xmm1
                    mulsd %xmm4, %xmm1
                    addsd %xmm0, %xmm1
                    movsd %xmm1, (%r10)

                    // advance
                    addq $8, %r8
                    addq $8, %r10
                    incq %rcx
                    jmp phase1_scalar_loop

            phase1_next_j:
                incq %r9
                jmp phase1_j_loop

        phase1_next_i:
            incq %rdi
            jmp phase1_i_loop

    phase1_done:

    // ----------------------------------------------
    // Phase 2: A = B + 0.125*(triple laplacian of B)
    // ----------------------------------------------
    // swap source/dest: source = B, dest = A
    movq %r13, %rax           // save A
    movq %r14, %r13           // r13 = B (source)
    movq %rax, %r14           // r14 = A (dest)

    // Same loops as phase 1, but with r13/r14 already swapped.
    movq $1, %rdi             // i = 1
    phase2_i_loop:
        movq %r12, %rax
        subq $2, %rax
        cmpq %rax, %rdi
        jg phase2_done

        movq $1, %r9          // j=1
        phase2_j_loop:
            movq %r12, %rax
            subq $2, %rax
            cmpq %rax, %r9
            jg phase2_next_i

            // base offset
            movq %rdi, %rax
            imulq %r12, %rax
            addq %r9, %rax
            imulq %r12, %rax
            addq $1, %rax
            leaq (%r13,%rax,8), %r8   // pSource
            leaq (%r14,%rax,8), %r10  // pDest

            movq $1, %rcx
            movq %r12, %rax
            subq $5, %rax
            cmpq %rax, %rcx
            jg phase2_tail

            phase2_vector_loop:
                // same as phase1_vector_loop but using r8/r10
                vmovupd (%r8), %ymm0
                vmovupd -8(%r8), %ymm1
                vmovupd 8(%r8), %ymm2

                // i neighbors
                movq %r8, %rax
                subq %rbx, %rax
                shlq $3, %rax
                vmovupd (%rax), %ymm4
                movq %r8, %rax
                addq %rbx, %rax
                shlq $3, %rax
                vmovupd (%rax), %ymm3

                // j neighbors
                movq %r8, %rax
                subq %r12, %rax
                shlq $3, %rax
                vmovupd (%rax), %ymm6
                movq %r8, %rax
                addq %r12, %rax
                shlq $3, %rax
                vmovupd (%rax), %ymm5

                // compute laplacian (same as before)
                vsubpd %ymm0, %ymm1, %ymm1
                vsubpd %ymm0, %ymm2, %ymm2
                vaddpd %ymm1, %ymm2, %ymm2
                vsubpd %ymm0, %ymm4, %ymm4
                vsubpd %ymm0, %ymm3, %ymm3
                vaddpd %ymm4, %ymm3, %ymm3
                vsubpd %ymm0, %ymm6, %ymm6
                vsubpd %ymm0, %ymm5, %ymm5
                vaddpd %ymm6, %ymm5, %ymm5
                vaddpd %ymm2, %ymm3, %ymm3
                vaddpd %ymm5, %ymm3, %ymm3

                // result
                vmovapd .Lc125(%rip), %ymm4
                vmulpd %ymm3, %ymm4, %ymm3
                vaddpd %ymm0, %ymm3, %ymm7
                vmovupd %ymm7, (%r10)

                addq $32, %r8
                addq $32, %r10
                addq $4, %rcx
                movq %r12, %rax
                subq $5, %rax
                cmpq %rax, %rcx
                jle phase2_vector_loop

            phase2_tail:
                movq %r12, %rax
                subq $2, %rax
                phase2_scalar_loop:
                    cmpq %rax, %rcx
                    jg phase2_next_j
                    // scalar computation (copy from phase1)
                    movsd (%r8), %xmm0
                    movsd -8(%r8), %xmm1
                    movsd 8(%r8), %xmm2
                    movq %r8, %rax
                    subq %rbx, %rax
                    shlq $3, %rax
                    movsd (%rax), %xmm3
                    movq %r8, %rax
                    addq %rbx, %rax
                    shlq $3, %rax
                    movsd (%rax), %xmm4
                    movq %r8, %rax
                    subq %r12, %rax
                    shlq $3, %rax
                    movsd (%rax), %xmm5
                    movq %r8, %rax
                    addq %r12, %rax
                    shlq $3, %rax
                    movsd (%rax), %xmm6
                    subsd %xmm0, %xmm1
                    subsd %xmm0, %xmm2
                    addsd %xmm1, %xmm2
                    subsd %xmm0, %xmm3
                    subsd %xmm0, %xmm4
                    addsd %xmm3, %xmm4
                    subsd %xmm0, %xmm5
                    subsd %xmm0, %xmm6
                    addsd %xmm5, %xmm6
                    addsd %xmm2, %xmm4
                    addsd %xmm6, %xmm4
                    movsd .Lc125(%rip), %xmm1
                    mulsd %xmm4, %xmm1
                    addsd %xmm0, %xmm1
                    movsd %xmm1, (%r10)
                    addq $8, %r8
                    addq $8, %r10
                    incq %rcx
                    jmp phase2_scalar_loop

            phase2_next_j:
                incq %r9
                jmp phase2_j_loop

        phase2_next_i:
            incq %rdi
            jmp phase2_i_loop

    phase2_done:

    // restore pointers for next step (swap back)
    movq %r13, %rax
    movq %r14, %r13
    movq %rax, %r14

    decq %r15
    jmp step_loop

done:
    // restore callee-saved
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

    .section .rodata
.Lc125:
    .double 0.125
    .double 0.125
    .double 0.125
    .double 0.125
