    .text
    .globl syrk
    .type syrk, @function

syrk:
    push    %rbx
    vzeroupper

    # Keep alpha and beta in xmm0 and xmm1 (they are preserved by our computation)

    # m & -4 for vector part limit
    mov     %rsi, %rbx
    and     $-4, %rbx           # rbx = m rounded down to multiple of 4

    # r9 = C (current row pointer)
    mov     %rdx, %r9

    # Outer loop over i = 0 .. n-1
    xor     %edx, %edx          # rdx = i (row index)
.Louter:
    cmp     %rdi, %rdx
    jge     .Ldone

    # r8 = A + i*m  (row i of A)
    mov     %rcx, %r8
    imul    %rsi, %rdx, %rax
    shl     $3, %rax
    add     %rax, %r8

    # r10 = row j of A, initially A (row 0)
    mov     %rcx, %r10

    # r11 = j = 0
    xor     %r11d, %r11d

.Linner:
    cmp     %rdx, %r11
    jg      .Lnext_i

    # Compute dot product: sum_{k=0}^{m-1} A[i][k] * A[j][k]
    vxorpd  %ymm2, %ymm2, %ymm2   # accumulator

    # Vector part: k = 0 .. rbx-1 step 4
    xor     %eax, %eax          # k index
    mov     %rbx, %rax          # loop up to rbx (multiple of 4)
    test    %rax, %rax
    jz      .Lvec_done

.Lvec_loop:
    vmovupd (%r8,%rax,8), %ymm3    # A[i][k..k+3]
    vmovupd (%r10,%rax,8), %ymm4    # A[j][k..k+3]
    vmulpd  %ymm4, %ymm3, %ymm3    # A[i]*A[j]
    vaddpd  %ymm3, %ymm2, %ymm2    # accumulate
    add     $4, %rax
    cmp     %rbx, %rax
    jl      .Lvec_loop

.Lvec_done:
    # Reduce ymm2 to scalar sum
    vextractf128 $1, %ymm2, %xmm5
    vaddpd  %xmm5, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    vmovddup %xmm2, %xmm2       # broadcast low to both

    # xmm2 now contains d (dot product) (low qword)

    # Scalar tail: k = rbx .. m-1
    mov     %rbx, %rax
.Lscalar_tail:
    cmp     %rsi, %rax
    jge     .Ltail_done
    vmovsd  (%r8,%rax,8), %xmm3
    vmovsd  (%r10,%rax,8), %xmm4
    vmulsd  %xmm4, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    inc     %rax
    jmp     .Lscalar_tail

.Ltail_done:
    # d is in low qword of xmm2

    # Compute C[i][j] = beta * C[i][j] + alpha * d
    mov     (%r9,%r11,8), %xmm3    # load C[i][j]
    vmulsd  %xmm1, %xmm3, %xmm3    # beta * C
    vmulsd  %xmm0, %xmm2, %xmm2    # alpha * d
    vaddsd  %xmm2, %xmm3, %xmm3    # result
    mov     %xmm3, (%r9,%r11,8)    # store back

    # Advance j and row-j pointer
    inc     %r11
    add     %rsi, %r10          # r10 += m (to next row of A)
    jmp     .Linner

.Lnext_i:
    # Advance C row pointer by 8*n
    lea     (%r9,%rdi,8), %r9
    # Increment i
    inc     %rdx
    jmp     .Louter

.Ldone:
    vzeroupper
    pop     %rbx
    ret
    .size syrk, .-syrk
