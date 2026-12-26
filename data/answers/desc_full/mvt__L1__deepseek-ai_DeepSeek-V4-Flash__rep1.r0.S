    .text
    .globl mvt
    .type mvt, @function

mvt:
    # rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $8, %rsp           # align stack

    # Save n and base pointers
    mov     %rdi, %r15         # n
    mov     %rsi, %r12         # x1
    mov     %rdx, %r13         # x2
    mov     %rcx, %r14         # y_1
    mov     %r8, %rbx          # y_2
    mov     %r9, %rbp          # A

    # ---- Phase 1: x1[i] += sum_j A[i][j] * y_1[j] ----
    xor     %r10, %r10         # i = 0
.L1_outer:
    cmp     %r15, %r10
    jge     .L1_done

    vxorpd  %ymm0, %ymm0, %ymm0  # accumulator = 0
    xor     %r11, %r11           # j = 0
    mov     %r10, %rax
    imul    %r15, %rax           # i*n
    lea     (%rbp,%rax,8), %rax  # row pointer

.L1_inner:
    cmp     %r15, %r11
    jge     .L1_row_done

    # Load 4 y_1 values (if possible)
    mov     %r11, %rcx
    add     $4, %rcx
    cmp     %r15, %rcx
    jg      .L1_scalar

    vmovupd (%r14,%r11,8), %ymm1       # y_1[j..j+3]
    vmovupd (%rax,%r11,8), %ymm2       # A[i][j..j+3]
    vfmadd231pd %ymm2, %ymm1, %ymm0    # acc += A * y_1

    add     $4, %r11
    jmp     .L1_inner

.L1_scalar:
    mov     (%r14,%r11,8), %xmm1   # scalar y_1[j]
    mov     (%rax,%r11,8), %xmm2   # scalar A[i][j]
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    inc     %r11
    cmp     %r15, %r11
    jl      .L1_scalar

.L1_row_done:
    # Horizontal add 4 doubles
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0   # low 64 bits = sum

    # Add to x1[i]
    movsd   (%r12,%r10,8), %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    movsd   %xmm1, (%r12,%r10,8)

    inc     %r10
    jmp     .L1_outer
.L1_done:

    # ---- Phase 2: x2[i] += sum_j A[j][i] * y_2[j] ----
    xor     %r10, %r10          # i = 0
.L2_outer:
    cmp     %r15, %r10
    jge     .L2_done

    vxorpd  %ymm0, %ymm0, %ymm0 # acc = 0
    xor     %r11, %r11          # j = 0

.L2_inner:
    cmp     %r15, %r11
    jge     .L2_row_done

    # j+4 <= n? Use 4-wide
    mov     %r11, %rcx
    add     $4, %rcx
    cmp     %r15, %rcx
    jg      .L2_scalar

    # Load y_2[j..j+3]
    vmovupd (%rbx,%r11,8), %ymm1
    # Load A[j][i] for j=0..3 (column i, strided n)
    mov     %r11, %rdx
    imul    %r15, %rdx          # j*n
    add     %r10, %rdx          # + i
    lea     (%rbp,%rdx,8), %rcx
    vmovupd (%rcx), %ymm2
    # But that's only A[j][i] for one j — wrong for vector.
    # Need to handle column-wise separately — use scalar for simplicity.
    jmp     .L2_scalar

.L2_scalar:
    mov     %r11, %rdx
    imul    %r15, %rdx
    add     %r10, %rdx
    movsd   (%rbp,%rdx,8), %xmm2   # A[j][i]
    movsd   (%rbx,%r11,8), %xmm1   # y_2[j]
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    inc     %r11
    cmp     %r15, %r11
    jl      .L2_scalar

.L2_row_done:
    # horizontal sum
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

    movsd   (%r13,%r10,8), %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    movsd   %xmm1, (%r13,%r10,8)

    inc     %r10
    jmp     .L2_outer
.L2_done:

    add     $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size mvt, .-mvt
