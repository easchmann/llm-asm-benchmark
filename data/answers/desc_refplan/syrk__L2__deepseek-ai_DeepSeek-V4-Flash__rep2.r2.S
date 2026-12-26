    .text
    .globl syrk
    .type syrk, @function

syrk:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    vzeroupper

    # Save parameters
    mov     %rdi, %r13          # n
    mov     %rsi, %r14          # m
    mov     %rdx, %r12          # C
    mov     %rcx, %r15          # A
    # alpha in xmm0, beta in xmm1

    # Keep alpha and beta in xmm6, xmm7 (callee-saved registers)
    vmovapd %xmm0, %xmm6
    vmovapd %xmm1, %xmm7

    # rbx = m & -4 (vector limit for dot product)
    mov     %r14, %rbx
    and     $-4, %rbx

    # Outer loop over i = 0 .. n-1
    xor     %r8d, %r8d          # r8 = i
.Louter:
    cmp     %r13, %r8
    jge     .Ldone

    # r9 = A + i*m (row i of A)
    mov     %r15, %r9
    mov     %r8, %rax
    imul    %r14, %rax
    shl     $3, %rax
    add     %rax, %r9

    # r10 = row j of A, initially A (row 0)
    mov     %r15, %r10

    # r11 = j = 0
    xor     %r11d, %r11d

.Linner:
    cmp     %r8, %r11
    jg      .Lnext_i

    # Compute dot product: sum_{k=0}^{m-1} A[i][k] * A[j][k]
    vxorpd  %ymm2, %ymm2, %ymm2   # accumulator

    # Vector part: k = 0 .. rbx-1 step 4
    xor     %eax, %eax          # k index
    test    %rbx, %rbx
    jz      .Lvec_done

.Lvec_loop:
    vmovupd (%r9,%rax,8), %ymm3    # A[i][k..k+3]
    vmovupd (%r10,%rax,8), %ymm4   # A[j][k..k+3]
    vmulpd  %ymm4, %ymm3, %ymm3    # A[i]*A[j]
    vaddpd  %ymm3, %ymm2, %ymm2    # accumulate
    add     $4, %rax
    cmp     %rbx, %rax
    jl      .Lvec_loop

.Lvec_done:
    # Reduce ymm2 to scalar sum in xmm2
    vextractf128 $1, %ymm2, %xmm5
    vaddpd  %xmm5, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2

    # Scalar tail: k = rbx .. m-1
    mov     %rbx, %rax
.Lscalar_tail:
    cmp     %r14, %rax
    jge     .Ltail_done
    vmovsd  (%r9,%rax,8), %xmm3
    vmovsd  (%r10,%rax,8), %xmm4
    vmulsd  %xmm4, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    inc     %rax
    jmp     .Lscalar_tail

.Ltail_done:
    # d is in low qword of xmm2
    # Compute C[i][j] = beta * C[i][j] + alpha * d
    movsd   (%r12,%r11,8), %xmm3    # load C[i][j]  (r12 = C)
    vmulsd  %xmm7, %xmm3, %xmm3    # beta * C
    vmulsd  %xmm6, %xmm2, %xmm2    # alpha * d
    vaddsd  %xmm2, %xmm3, %xmm3    # result
    movsd   %xmm3, (%r12,%r11,8)   # store back

    # Advance j and row-j pointer
    inc     %r11
    add     %r14, %r10          # r10 += m (to next row of A)
    jmp     .Linner

.Lnext_i:
    # Advance C row pointer by 8*n
    lea     (%r12,%r13,8), %r12
    # Increment i
    inc     %r8
    jmp     .Louter

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size syrk, .-syrk
