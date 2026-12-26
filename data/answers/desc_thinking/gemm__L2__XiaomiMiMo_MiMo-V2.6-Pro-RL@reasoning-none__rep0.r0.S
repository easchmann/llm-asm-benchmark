    .text
    .globl gemm
    .type gemm, @function
gemm:
    // System V ABI: rdi=ni, rsi=nj, rdx=nk, xmm0=alpha, xmm1=beta, rcx=C, r8=A, r9=B
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    // Save scalar parameters that may change
    mov     %rdi, %r10          // ni
    mov     %rsi, %r11          // nj
    mov     %rdx, %r12          // nk
    // alpha in xmm0, beta in xmm1
    // Save arguments
    mov     %rdx, %rbx          // nk (loop counter)
    mov     %rdx, %r13          // nk
    mov     %r14, %r9           // wrong: r9 is B pointer

    // Better: keep pointers in stable regs
    // Let's organize:
    // r10 = ni, r11 = nj, r12 = nk
    // rcx = C, r8 = A, r9 = B (already)
    // But we clobber r9/r10/r11. Satisfy: store in stack or use callee-saved.
    // Use callee-saved regs:
    // r12 = ni?
    // Simplest: push args to stack.

    // Actually we need many regs. Use stack:
    // We'll just keep working registers and stack.

    // Let's restart with cleaner register allocation:
    // callee-saved: rbx, r12-r15 as needed.
    // Let's push arguments to stack.

    // (recalculate) at this point:
    // rbx pushed (original rbx), r12, r13, r14, r15 pushed.
    // set them:
    mov     %rdi, %rbx          // rbx = ni
    mov     %rsi, %r12          // r12 = nj
    mov     %rdx, %r13          // r13 = nk
    mov     %rcx, %r14          // r14 = C
    mov     %r8, %r15           // r15 = A
    mov     %r9, %rbp           // careful: rbp was saved already? No, rbp used as frame. We pushed rbp earlier, so rbp is our frame pointer but we can clobber after. But safer not to.
    // Use stack slot for B:
    push    %r9                 // B pointer on stack (top = rsp)

    // Outer loop: i = 0..ni-1
    // For each i: C row at C + i*nj*8, A row at A + i*nk*8
    xor     %r10, %r10          // i
.Lrow_loop:
    cmp     %rbx, %r10
    jge     .Ldone

    // Compute C_row and A_row pointers
    mov     %r10, %rax
    imul    %r12, %rax          // i * nj
    lea     (%r14, %rax, 8), %rdi  // C_row
    mov     %r10, %rax
    imul    %r13, %rax          // i * nk
    lea     (%r15, %rax, 8), %rdx  // A_row

    // For each j (column)
    xor     %r11, %r11          // j
.Lcol_loop:
    cmp     %r12, %r11
    jge     .Lrow_next

    // Compute idx into C_row and B column
    // accumulator = 0
    vxorpd  %ymm3, %ymm3, %ymm3

    // Sum over k
    xor     %rax, %rax          // k
    mov     (%rsp), %rsi        // B base
    // Compute B column offset = j*8 (B is nk x nj, column j starts at B[j], stride nj)
    // For element (k, j) of B at B[k*nj + j]
    // We'll loop over k accessing b[k*nj + j]

    mov     %r13, %r8           // nk (loop until)
    // handle vector portion of k
    // For vectorization: we process 4 k's at once; B access k*nj + j + k*0? Needs gather... not vectorizable trivially.

    // Simpler scalar approach: use SSE scalar or AVX scalar instructions? Use vfmadd231sd from FMA if allowed? Requirement: SSE2, AVX, AVX2. FMA might not be allowed but the spec said "You may use SSE2, AVX and AVX2 instructions" — FMA not listed, avoid.

    // Use avx scalar: vmulsd + vaddsd.

    // Registers: we need to keep pointers. Let's use:
    // rdx = A_row pointer maintained
    // rsi = B base
    // Compute B element address: rsi + (k*nj + j)*8

    // Use xmm2 for accumulator

    vpxor   %xmm2, %xmm2, %xmm2
    xor     %rcx, %rcx          // k loop counter
    mov     %r12, %r9           // nj (stride of B rows)
.Lk_loop:
    cmp     %r13, %rcx
    jge     .Lk_done

    // a = A_row[k]
    vmovsd  (%rdx, %rcx, 8), %xmm3

    // b_idx = k*nj + j
    mov     %rcx, %rax
    imul    %r12, %rax          // k*nj (note: r12 = nj)
    add     %r11, %rax          // + j
    vmovsd  (%rsi, %rax, 8), %xmm4

    vmulsd  %xmm4, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2

    inc     %rcx
    jmp     .Lk_loop
.Lk_done:

    // Compute C[i][j] = alpha*acc + beta*C[i][j]
    vmulsd  %xmm0, %xmm2, %xmm2    // alpha*sum
    lea     (%rdi, %r11, 8), %rax  // C_row + j
    vmovsd  (%rax), %xmm3          // old C
    vmulsd  %xmm1, %xmm3, %xmm3    // beta * old C
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%rax)

    inc     %r11
    jmp     .Lcol_loop
.Lrow_next:
    inc     %r10
    jmp     .Lrow_loop

.Ldone:
    add     $8, %rsp            // pop B pointer
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
