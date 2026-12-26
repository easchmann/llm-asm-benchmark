    .text
    .globl heat3d
    .type heat3d, @function

# void heat3d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

heat3d:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $8, %rsp           # align stack

    mov     %rsi, %r12         # n
    mov     %rdi, %r13         # tsteps
    mov     %rdx, %r14         # A
    mov     %rcx, %r15         # B

    # Calculate n*n in rbx
    mov     %r12, %rax
    imul    %r12, %rax
    mov     %rax, %rbx         # rbx = n*n

    # Calculate n-2 and n-1 for loops
    mov     %r12, %r10
    sub     $2, %r10           # r10 = n-2 (loop bound)

    # Precompute constants
    vmovsd  .LC0(%rip), %xmm15  # 0.125

    # Outer loop over tsteps
    xor     %r11, %r11         # tstep counter
tstep_loop:
    cmp     %r13, %r11
    jge     done

    # First pass: compute B from A
    # for i = 1 to n-2
    mov     $1, %rax           # i
i_loop_B:
    cmp     %r10, %rax
    jg      i_done_B

    # for j = 1 to n-2
    mov     $1, %rdx           # j
j_loop_B:
    cmp     %r10, %rdx
    jg      j_done_B

    # for k = 1 to n-2
    mov     $1, %rcx           # k
k_loop_B:
    cmp     %r10, %rcx
    jg      k_done_B

    # Compute index = ((i*n + j)*n + k)
    mov     %rax, %r8
    imul    %r12, %r8          # i*n
    add     %rdx, %r8          # + j
    imul    %r12, %r8          # * n
    add     %rcx, %r8          # + k

    # Load A[i][j][k]
    vmovsd  (%r14,%r8,8), %xmm0

    # A[i+1][j][k]
    mov     %r8, %r9
    add     %rbx, %r9          # + n*n
    vmovsd  (%r14,%r9,8), %xmm1
    vsubsd  %xmm0, %xmm1, %xmm1
    vsubsd  %xmm0, %xmm1, %xmm1   # A[i+1] - 2*A[i]

    # A[i-1][j][k]
    sub     %rbx, %r8          # - n*n
    vmovsd  (%r14,%r8,8), %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1   # (A[i+1] - 2A[i]) + A[i-1]

    # A[i][j+1][k]
    mov     %r8, %r9
    add     %r12, %r9          # + n
    vmovsd  (%r14,%r9,8), %xmm3
    vsubsd  %xmm0, %xmm3, %xmm3
    vsubsd  %xmm0, %xmm3, %xmm3   # A[j+1] - 2*A[i]
    vaddsd  %xmm3, %xmm1, %xmm1

    # A[i][j-1][k]
    sub     %r12, %r8          # - n
    vmovsd  (%r14,%r8,8), %xmm4
    vaddsd  %xmm4, %xmm1, %xmm1   # + A[j-1]

    # A[i][j][k+1]
    mov     %r8, %r9
    add     $1, %r9
    vmovsd  (%r14,%r9,8), %xmm5
    vsubsd  %xmm0, %xmm5, %xmm5
    vsubsd  %xmm0, %xmm5, %xmm5   # A[k+1] - 2*A[i]
    vaddsd  %xmm5, %xmm1, %xmm1

    # A[i][j][k-1]
    sub     $1, %r8
    vmovsd  (%r14,%r8,8), %xmm6
    vaddsd  %xmm6, %xmm1, %xmm1   # + A[k-1]

    # Multiply by 0.125 and add A[i][j][k]
    vmulsd  %xmm15, %xmm1, %xmm1
    vaddsd  %xmm0, %xmm1, %xmm0

    # Store to B[i][j][k]
    mov     %r8, %r9
    vmovsd  %xmm0, (%r15,%r9,8)

    inc     %rcx
    jmp     k_loop_B
k_done_B:
    inc     %rdx
    jmp     j_loop_B
j_done_B:
    inc     %rax
    jmp     i_loop_B
i_done_B:

    # Second pass: compute A from B (swap roles)
    mov     $1, %rax           # i
i_loop_A:
    cmp     %r10, %rax
    jg      i_done_A

    mov     $1, %rdx           # j
j_loop_A:
    cmp     %r10, %rdx
    jg      j_done_A

    mov     $1, %rcx           # k
k_loop_A:
    cmp     %r10, %rcx
    jg      k_done_A

    # Compute index
    mov     %rax, %r8
    imul    %r12, %r8          # i*n
    add     %rdx, %r8          # + j
    imul    %r12, %r8          # * n
    add     %rcx, %r8          # + k

    # Load B[i][j][k]
    vmovsd  (%r15,%r8,8), %xmm0

    # B[i+1][j][k]
    mov     %r8, %r9
    add     %rbx, %r9
    vmovsd  (%r15,%r9,8), %xmm1
    vsubsd  %xmm0, %xmm1, %xmm1
    vsubsd  %xmm0, %xmm1, %xmm1

    # B[i-1][j][k]
    sub     %rbx, %r8
    vmovsd  (%r15,%r8,8), %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1

    # B[i][j+1][k]
    mov     %r8, %r9
    add     %r12, %r9
    vmovsd  (%r15,%r9,8), %xmm3
    vsubsd  %xmm0, %xmm3, %xmm3
    vsubsd  %xmm0, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm1, %xmm1

    # B[i][j-1][k]
    sub     %r12, %r8
    vmovsd  (%r15,%r8,8), %xmm4
    vaddsd  %xmm4, %xmm1, %xmm1

    # B[i][j][k+1]
    mov     %r8, %r9
    add     $1, %r9
    vmovsd  (%r15,%r9,8), %xmm5
    vsubsd  %xmm0, %xmm5, %xmm5
    vsubsd  %xmm0, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm1, %xmm1

    # B[i][j][k-1]
    sub     $1, %r8
    vmovsd  (%r15,%r8,8), %xmm6
    vaddsd  %xmm6, %xmm1, %xmm1

    vmulsd  %xmm15, %xmm1, %xmm1
    vaddsd  %xmm0, %xmm1, %xmm0

    # Store to A[i][j][k]
    mov     %r8, %r9
    vmovsd  %xmm0, (%r14,%r9,8)

    inc     %rcx
    jmp     k_loop_A
k_done_A:
    inc     %rdx
    jmp     j_loop_A
j_done_A:
    inc     %rax
    jmp     i_loop_A
i_done_A:

    inc     %r11
    jmp     tstep_loop

done:
    add     $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .section .rodata
.LC0:
    .double 0.125
    .size heat3d, .-heat3d
