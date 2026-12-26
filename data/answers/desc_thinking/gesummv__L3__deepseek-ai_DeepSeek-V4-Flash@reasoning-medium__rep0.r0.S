/* gesummv: Compute y = alpha*A*x + beta*B*x
   n in rdi, alpha in xmm0, beta in xmm1, A in rsi,
   B in rdx, tmp in rcx (unused), x in r8, y in r9.
   Uses AVX2 instructions. */

    .text
    .globl  gesummv
    .type   gesummv, @function

gesummv:
    // Save callee-saved registers
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    // Move arguments to callee-saved registers for stability
    mov     %rdi, %r12          // n
    mov     %rsi, %r13          // A
    mov     %rdx, %r14          // B
    mov     %rcx, %r15          // tmp (unused)
    mov     %r8,  %rbx          // x
    mov     %r9,  %rbp          // y

    // Preserve alpha and beta in XMM12, XMM13
    vmovapd %xmm0, %xmm12
    vmovapd %xmm1, %xmm13

    xor     %r11, %r11          // i = 0

.Lrow_loop:
    cmp     %r12, %r11
    jge     .Ldone

    // Compute rowA = A + i*n*8, rowB = B + i*n*8
    mov     %r11, %rax
    imul    %r12, %rax          // rax = i*n
    lea     (%r13,%rax,8), %rsi // rowA
    lea     (%r14,%rax,8), %rdx // rowB

    // Compute vector_count = n - (n%8), rem = n%8
    mov     %r12, %rcx
    and     $7, %rcx            // rem = n % 8
    mov     %r12, %rax
    sub     %rcx, %rax          // vector_count
    mov     %rax, %r8           // r8 = vector_count

    // Initialize vector accumulators
    vxorpd  %ymm2, %ymm2, %ymm2 // accA0
    vxorpd  %ymm3, %ymm3, %ymm3 // accA1
    vxorpd  %ymm4, %ymm4, %ymm4 // accB0
    vxorpd  %ymm5, %ymm5, %ymm5 // accB1

    // If vector_count == 0, go straight to scalar remainder
    test    %r8, %r8
    jz      .Lscalar_zero

    // Vector loop: process 8 doubles at a time
    xor     %r9, %r9            // j = 0

.Lvec_loop:
    cmp     %r8, %r9
    jge     .Lvec_done

    // Load x[j..j+7]
    vmovupd (%rbx,%r9,8), %ymm6       // x[j..j+3]
    vmovupd 32(%rbx,%r9,8), %ymm7     // x[j+4..j+7]

    // Load A[j..j+7] and accumulate dotA
    vmovupd (%rsi,%r9,8), %ymm8       // A[j..j+3]
    vmovupd 32(%rsi,%r9,8), %ymm9     // A[j+4..j+7]
    vmulpd  %ymm8, %ymm6, %ymm10
    vaddpd  %ymm10, %ymm2, %ymm2
    vmulpd  %ymm9, %ymm7, %ymm10
    vaddpd  %ymm10, %ymm3, %ymm3

    // Load B[j..j+7] and accumulate dotB
    vmovupd (%rdx,%r9,8), %ymm8       // B[j..j+3]
    vmovupd 32(%rdx,%r9,8), %ymm9     // B[j+4..j+7]
    vmulpd  %ymm8, %ymm6, %ymm10
    vaddpd  %ymm10, %ymm4, %ymm4
    vmulpd  %ymm9, %ymm7, %ymm10
    vaddpd  %ymm10, %ymm5, %ymm5

    add     $8, %r9
    jmp     .Lvec_loop

.Lvec_done:
    // Combine the two vector accumulators
    vaddpd  %ymm3, %ymm2, %ymm2   // accA0 += accA1
    vaddpd  %ymm5, %ymm4, %ymm4   // accB0 += accB1

    // Horizontal sum of accA0 -> xmm0
    vextractf128 $1, %ymm2, %xmm0
    vaddpd  %xmm0, %xmm2, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

    // Horizontal sum of accB0 -> xmm1
    vextractf128 $1, %ymm4, %xmm1
    vaddpd  %xmm1, %xmm4, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1

    jmp     .Lscalar_part

.Lscalar_zero:
    // No vector part, initialize dotA=dotB=0 and j=0
    vxorpd  %xmm0, %xmm0, %xmm0
    vxorpd  %xmm1, %xmm1, %xmm1
    xor     %r9, %r9

.Lscalar_part:
    // r9 = j (current index), rcx = rem
    mov     %rcx, %rdi          // rdi = rem
    test    %rdi, %rdi
    jz      .Lno_remainder

.Lrem_loop:
    vmovsd  (%rbx,%r9,8), %xmm2   // x[j]
    vmovsd  (%rsi,%r9,8), %xmm3   // A[j]
    vmovsd  (%rdx,%r9,8), %xmm4   // B[j]

    vmulsd  %xmm3, %xmm2, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm0   // dotA += A[j]*x[j]

    vmulsd  %xmm4, %xmm2, %xmm5
    vaddsd  %xmm5, %xmm1, %xmm1   // dotB += B[j]*x[j]

    inc     %r9
    dec     %rdi
    jnz     .Lrem_loop

.Lno_remainder:
    // Compute y[i] = alpha*dotA + beta*dotB
    vmulsd  %xmm12, %xmm0, %xmm0  // alpha * dotA
    vmulsd  %xmm13, %xmm1, %xmm1  // beta  * dotB
    vaddsd  %xmm0, %xmm1, %xmm0
    vmovsd  %xmm0, (%rbp,%r11,8)  // store to y[i]

    inc     %r11
    jmp     .Lrow_loop

.Ldone:
    // Restore callee-saved registers
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size   gesummv, .-gesummv
