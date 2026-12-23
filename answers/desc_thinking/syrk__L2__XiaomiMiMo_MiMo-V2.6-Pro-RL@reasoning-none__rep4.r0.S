        .text
        .globl  syrk
        .type   syrk, @function
        .p2align 4
syrk:
        // Arguments (System V AMD64):
        //   rdi = n
        //   rsi = m
        //   xmm0 = alpha
        //   xmm1 = beta
        //   rdx  = C
        //   rcx  = A

        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        subq    $40, %rsp                 // allocate scratch space for row pointers
        movq    %rdi, 32(%rsp)            // save n
        movq    %rsi, 24(%rsp)            // save m

        // Leftover register usage after saving:
        //   rdi = n         (loop bound)
        //   rsi = m
        //   rdx = C
        //   rcx = A
        //   xmm0 = alpha
        //   xmm1 = beta

        vmovsd  %xmm0, 0(%rsp)            // saved alpha (re-broadcast later)

        // Broadcast scalar alpha and beta
        vbroadcastsd 0(%rsp), %ymm0      // ymm0 = (alpha, alpha, alpha, alpha)
        vbroadcastsd %xmm1, %ymm1      // ymm1 = (beta, beta, beta, beta)

        movq    %rdi, %rax

        // Indexing:
        // Row i of C starts at index i*(i+1)/2 (packed lower triangle, column-major within row)...
        // But matrix C is stored full row-major n*n. Row i offset = i*n.
        // Row i of A offset = i*m.

        // Registers:
        //   r12 = C base
        //   r13 = A base
        //   r14 = n
        //   r15 = m
        //   rbx = i
        //   rdi = j (inner column counter)

        movq    %rdx, %r12               // C base
        movq    %rcx, %r13               // A base
        movq    %rdi, %r14               // n
        movq    %rsi, %r15               // m

        xorq    %rbx, %rbx               // i = 0

.L_row_loop:
        cmpq    %r14, %rbx
        jge     .L_done

        // Compute row pointers:
        //   pC = C + i * n * 8
        //   pA = A + i * m * 8
        movq    %rbx, %rax
        imulq   %r14, %rax               // i * n
        leaq    (%r12, %rax, 8), %r8    // pC = C + (i*n)*8
        movq    %rbx, %rax
        imulq   %r15, %rax               // i * m
        leaq    (%r13, %rax, 8), %r9    // pA = A + (i*m)*8

        // Iterate over columns j = 0 .. i (inclusive)
        xorq    %rdi, %rdi               // j = 0

.L_col_loop:
        cmpq    %rbx, %rdi
        jg      .L_row_done

        // Compute:
        //   dot = sum_{k=0}^{m-1} A[i,k]*A[j,k] = rowA_i · rowA_j
        //   C[i,j] = alpha * dot + beta * C[i,j]

        // pAj = A + j * m * 8
        movq    %rdi, %rax
        imulq   %r15, %rax               // j * m
        leaq    (%r13, %rax, 8), %r10   // pAj

        // Inner dot-product using AVX
        vpxor   %ymm2, %ymm2, %ymm2     // accumulator = 0 (8 doubles)
        vpxor   %ymm3, %ymm3, %ymm3     // second accumulator
        vpxor   %ymm4, %ymm4, %ymm4     // third accumulator
        vpxor   %ymm5, %ymm5, %ymm5     // fourth accumulator

        movq    %r15, %rcx              // m counter
        movq    %r10, %rsi              // pAj
        movq    %r9,  %rdx              // pAi

        // Process 32 doubles per iteration (4 * 8)
        movq    %rcx, %rax
        shrq    $5, %rax                // count = m / 32
        jz      .L_dot_remainder16

.L_dot32_loop:
        vmovupd (%rsi), %ymm6
        vmovupd 32(%rsi), %ymm7
        vmovupd 64(%rsi), %ymm8
        vmovupd 96(%rsi), %ymm9
        vmovupd (%rdx), %ymm10
        vmovupd 32(%rdx), %ymm11
        vmovupd 64(%rdx), %ymm12
        vmovupd 96(%rdx), %ymm13
        vmulpd  %ymm6, %ymm10, %ymm14
        vaddpd  %ymm14, %ymm2, %ymm2
        vmulpd  %ymm7, %ymm11, %ymm14
        vaddpd  %ymm14, %ymm3, %ymm3
        vmulpd  %ymm8, %ymm12, %ymm14
        vaddpd  %ymm14, %ymm4, %ymm4
        vmulpd  %ymm9, %ymm13, %ymm14
        vaddpd  %ymm14, %ymm5, %ymm5
        addq    $128, %rsi
        addq    $128, %rdx
        decq    %rax
        jnz     .L_dot32_loop

.L_dot_remainder16:
        // Handle remaining 16 doubles
        movq    %rcx, %rax
        andq    $31, %rax               // m % 32
        shrq    $4, %rax                // / 16
        jz      .L_dot_remainder8

        vmovupd (%rsi), %ymm6
        vmovupd 32(%rsi), %ymm7
        vmovupd (%rdx), %ymm8
        vmovupd 32(%rdx), %ymm9
        vmulpd  %ymm6, %ymm8, %ymm10
        vaddpd  %ymm10, %ymm2, %ymm2
        vmulpd  %ymm7, %ymm9, %ymm10
        vaddpd  %ymm10, %ymm3, %ymm3
        addq    $64, %rsi
        addq    $64, %rdx

.L_dot_remainder8:
        // Handle remaining 8 doubles
        movq    %rcx, %rax
        andq    $31, %rax               // m % 32
        andq    $15, %rax               // (m % 32) % 16
        shrq    $3, %rax                // / 8
        jz      .L_dot_remainder1

        vmovupd (%rsi), %ymm6
        vmovupd (%rdx), %ymm7
        vmulpd  %ymm6, %ymm7, %ymm8
        vaddpd  %ymm8, %ymm2, %ymm2
        addq    $32, %rsi
        addq    $32, %rdx

.L_dot_remainder1:
        // Handle remaining 0-7 doubles with scalar SSE
        movq    %rcx, %rax
        andq    $7, %rax                // m % 8
        jz      .L_dot_reduce

        xorpd   %xmm4, %xmm4
.L_dot_scalar_loop:
        vmovsd  (%rsi), %xmm5
        vmovsd  (%rdx), %xmm6
        vmulsd  %xmm5, %xmm6, %xmm7
        vaddsd  %xmm7, %xmm4, %xmm4
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %rax
        jnz     .L_dot_scalar_loop

        // Add scalar partial sum to ymm2 (lane 0)
        vextractf128 $0, %ymm2, %xmm5   // lower half
        vaddsd  %xmm4, %xmm5, %xmm5
        vzeroupper                       // clean upper bits
        vinsertf128 $0, %xmm5, %ymm2, %ymm2

.L_dot_reduce:
        // Reduce ymm2 + ymm3 + ymm4 + ymm5 to scalar
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm4, %ymm2, %ymm2
        vaddpd  %ymm5, %ymm2, %ymm2

        vhaddpd %ymm2, %ymm2, %ymm2
        vextractf128 $1, %ymm2, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2
        // xmm2[0] = dot product

        // Load C[i,j]
        leaq    (%r8, %rdi, 8), %rax    // pC_j = pC + j*8
        vmovsd  (%rax), %xmm3

        // C[i,j] = alpha * dot + beta * C[i,j]
        vextractf128 $0, %ymm0, %xmm4  // xmm4[0] = alpha
        vmulsd  %xmm2, %xmm4, %xmm2    // alpha * dot
        vextractf128 $0, %ymm1, %xmm5  // xmm5[0] = beta
        vmulsd  %xmm3, %xmm5, %xmm3    // beta * C[i,j]
        vaddsd  %xmm2, %xmm3, %xmm2
        vmovsd  %xmm2, (%rax)

        incq    %rdi
        jmp     .L_col_loop

.L_row_done:
        incq    %rbx
        jmp     .L_row_loop

.L_done:
        vzeroupper
        addq    $40, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size syrk, .-syrk
