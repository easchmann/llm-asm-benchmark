    .text
    .globl trmm
    .type trmm, @function

trmm:
    push   %rbp
    mov    %rsp, %rbp
    push   %r15
    push   %r14
    push   %r13
    push   %r12
    push   %r11
    push   %r10
    push   %r9
    push   %r8
    sub    $8, %rsp

    mov    %rdi, %r12          # m
    mov    %rsi, %r13          # n
    mov    %rdx, %r14          # A
    mov    %rcx, %r15          # B
    movsd  %xmm0, -16(%rbp)   # save alpha on stack

    mov    %r13, %r10
    shr    $2, %r10            # r10 = n/4

    xor    %rax, %rax          # i = 0
.Louter:
    cmp    %r12, %rax
    jge    .Ldone

    # r8 = &B[i][0] = B + i*n*8
    mov    %rax, %r8
    imul   %r13, %r8
    shl    $3, %r8
    lea    (%r15,%r8), %r8

    # --- SIMD column groups ---
    xor    %rcx, %rcx
.Lsimd_j:
    cmp    %r10, %rcx
    jge    .Ltail

    # r9 = j4 * 32 (byte offset within row)
    mov    %rcx, %r9
    shl    $5, %r9

    # acc = B[i][group]  (the A[i][i]=1 * B[i][j] term)
    vmovupd (%r8,%r9), %ymm1

    # k-loop: k = i+1 to m-1
    lea    (%rax,1), %rdx
.Lk:
    cmp    %r12, %rdx
    jge    .Lkdone

    # A[k][i] at A + (k*m + i)*8
    mov    %rdx, %r11
    imul   %r12, %r11
    add    %rax, %r11
    shl    $3, %r11
    movsd  (%r14,%r11), %xmm2
    vbroadcastsd %xmm2, %ymm2

    # B[k][group] at B + k*n*8 + j4*32
    mov    %rdx, %r11
    imul   %r13, %r11
    shl    $3, %r11
    add    %r9, %r11
    vmovupd (%r15,%r11), %ymm3

    # acc += A[k][i] * B[k][group]
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1

    inc    %rdx
    jmp    .Lk
.Lkdone:
    # B_new[i][group] = alpha * acc
    movsd  -16(%rbp), %xmm0
    vbroadcastsd %xmm0, %ymm0
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r8,%r9)

    inc    %rcx
    jmp    .Lsimd_j

    # --- Scalar tail: columns (n/4)*4 to n-1 ---
.Ltail:
    vzeroupper

    mov    %r10, %rcx
    shl    $2, %rcx            # rcx = first tail column

.Ltail_j:
    cmp    %r13, %rcx
    jge    .Lnext_i

    # acc = B[i][j]
    movsd  (%r8,%rcx,8), %xmm1

    # k-loop
    lea    (%rax,1), %rdx
.Ltail_k:
    cmp    %r12, %rdx
    jge    .Ltail_kdone

    # A[k][i] at A + (k*m + i)*8
    mov    %rdx, %r11
    imul   %r12, %r11
    add    %rax, %r11
    shl    $3, %r11
    movsd  (%r14,%r11), %xmm2

    # B[k][j] at B + k*n*8 + j
    mov    %rdx, %r11
    imul   %r13, %r11
    add    %rcx, %r11
    shl    $3, %r11
    movsd  (%r15,%r11), %xmm3

    # acc += A[k][i] * B[k][j]
    mulsd  %xmm3, %xmm2
    addsd  %xmm2, %xmm1

    inc    %rdx
    jmp    .Ltail_k
.Ltail_kdone:
    # B_new[i][j] = alpha * acc
    movsd  -16(%rbp), %xmm2
    mulsd  %xmm2, %xmm1
    movsd  %xmm1, (%r8,%rcx,8)

    inc    %rcx
    jmp    .Ltail_j

.Lnext_i:
    inc    %rax
    jmp    .Louter

.Ldone:
    add    $8, %rsp
    pop    %r8
    pop    %r9
    pop    %r10
    pop    %r11
    pop    %r12
    pop    %r13
    pop    %r14
    pop    %r15
    pop    %rbp
    ret

    .size trmm, .-trmm
