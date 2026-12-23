    .text
    .globl mvt
    .type mvt, @function
mvt:
    endbr64

    // Arguments (System V):
    // rdi: n
    // rsi: x1
    // rdx: x2
    // rcx: y_1
    // r8:  y_2
    // r9:  A

    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    // After pushes: ret(8) + rbp(8) + 5*8 = 48 bytes, rsp is 16-aligned minus 8.
    sub     $8, %rsp        // Now rsp is 16-byte aligned.

    mov     %rcx, %r12      // r12 = y_1
    mov     %r8,  %r13      // r13 = y_2
    mov     %r9,  %r14      // r14 = A
    mov     %rsi, %r15      // r15 = x1
    mov     %rdx, %r8       // r8  = x2 (rdx no longer needed)

    cmp     $1, %rdi
    jl      .Lend           // n < 1 safety check

    xor     %ebx, %ebx      // i = 0

.Louter:
    cmp     %rdi, %rbx
    jge     .LouterEnd

    // rax = &A[i, 0] = A + i*n*8
    mov     %rbx, %rax
    imul    %rdi, %rax
    shl     $3, %rax
    add     %r14, %rax

    // r11 = &x1[i]
    lea     (%r15, %rbx, 8), %r11

    // xmm8 = y2[i]  (keep this invariant through the scalar tail)
    movsd   (%r13, %rbx, 8), %xmm8

    // ymm5 = broadcast(y2[i])
    vbroadcastsd %xmm8, %ymm5

    // ymm6 = 0  (accumulator for dot product of row i with y1)
    vpxor   %ymm6, %ymm6, %ymm6

    mov     %rdi, %rcx
    and     $~3, %rcx               // rcx = n & ~3

    xor     %edx, %edx              // j = 0

    test    %rcx, %rcx
    jz      .LinnerScalarStart

.LinnerVec:
    cmp     %rcx, %rdx
    jge     .LinnerVecEnd

    vmovupd (%rax, %rdx, 8), %ymm0          // A[i, j:j+3]
    vmovupd (%r12, %rdx, 8), %ymm2          // y1[j:j+3]

    vmulpd  %ymm2, %ymm0, %ymm4
    vaddpd  %ymm4, %ymm6, %ymm6             // acc += A * y1

    vmulpd  %ymm5, %ymm0, %ymm3             // A * y2[i]
    vaddpd  (%r8, %rdx, 8), %ymm3, %ymm3    // + x2
    vmovupd %ymm3, (%r8, %rdx, 8)           // x2[j:j+3] = ...

    add     $4, %rdx
    jmp     .LinnerVec
.LinnerVecEnd:

.LinnerScalarStart:
    // Horizontal reduction of ymm6 into xmm7 (low scalar).
    vextractf128 $1, %ymm6, %xmm0
    vaddpd  %xmm0, %xmm6, %xmm6
    vhaddpd %xmm6, %xmm6, %xmm6             // xmm6[0] = partial sum
    movsd   %xmm6, %xmm7                    // xmm7[0] = acc (scalar)

    cmp     %rdi, %rdx
    jge     .LinnerScalarEnd

.LinnerScalar:
    // Scalar tail: j in [rdx, rdi)
    movsd   (%rax, %rdx, 8), %xmm0          // xmm0 = A[i, j]

    // x2[j] += y2[i] * A[i, j]
    movsd   %xmm0, %xmm1                    // xmm1 = A[i, j]
    mulsd   %xmm8, %xmm1                    // xmm1 = y2[i] * A[i, j]
    addsd   (%r8, %rdx, 8), %xmm1           // xmm1 += x2[j]
    movsd   %xmm1, (%r8, %rdx, 8)           // store x2[j]

    // acc += A[i, j] * y1[j]
    mulsd   (%r12, %rdx, 8), %xmm0          // xmm0 *= y1[j]
    addsd   %xmm0, %xmm7                    // acc += ...

    inc     %rdx
    cmp     %rdi, %rdx
    jl      .LinnerScalar

.LinnerScalarEnd:
    // x1[i] += acc
    addsd   (%r11), %xmm7
    movsd   %xmm7, (%r11)

    inc     %rbx
    jmp     .Louter

.LouterEnd:
    vzeroupper

    add     $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

.Lend:
    add     $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .section .note.GNU-stack,"",@progbits
