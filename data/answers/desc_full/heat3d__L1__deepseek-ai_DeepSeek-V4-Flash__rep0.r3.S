    .text
    .globl heat3d
    .type heat3d, @function

heat3d:
    # Arguments:
    #   rdi = tsteps
    #   rsi = n
    #   rdx = A
    #   rcx = B

    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $8, %rsp

    # Save arguments
    mov     %rdi, %r14        # tsteps
    mov     %rsi, %r15        # n
    mov     %rdx, %r12        # A
    mov     %rcx, %r13        # B

    # Constant 0.125
    movsd   .LC0(%rip), %xmm15

    # Compute n^2 and n^2 * (n-2) 
    mov     %r15, %rax
    imul    %r15, %rax        # n*n
    mov     %rax, %r11        # n^2
    imul    %r15, %rax        # n^3

    # n-2
    lea     -2(%r15), %rbx    # loop bound (n-2)

    # Outer loop over tsteps
    xor     %r10, %r10
.Ltstep_loop:
    cmp     %r14, %r10
    jge     .Ldone

    # ======================
    # Step 1: B from A
    # ======================
    xor     %r8, %r8          # i loop (0-based)
.Li_loop_B:
    cmp     %rbx, %r8
    jge     .Lstep2_start

    # Compute row base pointers for i-1, i, i+1
    mov     %r8, %rax
    imul    %r11, %rax
    lea     (%r12,%rax,8), %rsi   # A + i*n^2*8

    lea     -1(%r8), %rax
    imul    %r11, %rax
    lea     (%r12,%rax,8), %rdi   # A + (i-1)*n^2*8

    lea     1(%r8), %rax
    imul    %r11, %rax
    lea     (%r12,%rax,8), %rdx   # A + (i+1)*n^2*8

    mov     %r8, %rax
    imul    %r11, %rax
    lea     (%r13,%rax,8), %rcx   # B + i*n^2*8

    xor     %r9, %r9          # j loop (0-based)
.Lj_loop_B:
    cmp     %rbx, %r9
    jge     .Lnext_i_B

    # row offsets for j
    mov     %r9, %rax
    imul    %r15, %rax        # j*n
    shl     $3, %rax          # j*n*8

    # Pointers for current j rows
    lea     (%rsi,%rax), %r0   # A[i][j]
    lea     (%rdi,%rax), %r1   # A[i-1][j]
    lea     (%rdx,%rax), %r2   # A[i+1][j]
    lea     (%rcx,%rax), %r3   # B[i][j]

    # j-1 and j+1 row pointers
    mov     %r9, %rax
    sub     $1, %rax
    imul    %r15, %rax
    shl     $3, %rax
    lea     (%rsi,%rax), %r11     # A[i][j-1]

    mov     %r9, %rax
    add     $1, %rax
    imul    %r15, %rax
    shl     $3, %rax
    lea     (%rsi,%rax), %r8      # A[i][j+1] - reuse r8

    xor     %rbp, %rbp        # k loop (0-based)
.Lk_loop_B:
    cmp     %rbx, %rbp
    jge     .Lnext_j_B

    # Scalar processing for element (i,j,k)
    mov     %rbp, %rax
    shl     $3, %rax          # k*8

    movsd   (%r0,%rax), %xmm0    # A[i][j][k]
    movsd   (%r1,%rax), %xmm1    # A[i-1][j][k]
    movsd   (%r2,%rax), %xmm2    # A[i+1][j][k]

    # term1 = 0.125*(A[i+1] - 2*A[i] + A[i-1])
    movsd   %xmm0, %xmm3
    addsd   %xmm0, %xmm3          # 2*A[i]
    movsd   %xmm2, %xmm4
    subsd   %xmm3, %xmm4          # A[i+1] - 2*A[i]
    addsd   %xmm1, %xmm4          # + A[i-1]
    mulsd   %xmm15, %xmm4         # *0.125

    # term2 = 0.125*(A[i][j+1] - 2*A[i] + A[i][j-1])
    movsd   (%r11,%rax), %xmm5    # A[i][j-1][k]
    movsd   (%r8,%rax), %xmm6     # A[i][j+1][k]

    movsd   %xmm0, %xmm7
    addsd   %xmm0, %xmm7          # 2*A[i]
    movsd   %xmm6, %xmm8
    subsd   %xmm7, %xmm8          # A[i][j+1] - 2*A[i]
    addsd   %xmm5, %xmm8          # + A[i][j-1]
    mulsd   %xmm15, %xmm8         # *0.125

    # term3 = 0.125*(A[i][j][k+1] - 2*A[i] + A[i][j][k-1])
    movsd   8(%r0,%rax), %xmm9    # A[i][j][k+1]
    movsd   -8(%r0,%rax), %xmm10  # A[i][j][k-1]

    movsd   %xmm0, %xmm11
    addsd   %xmm0, %xmm11         # 2*A[i]
    movsd   %xmm9, %xmm12
    subsd   %xmm11, %xmm12        # A[i][j][k+1] - 2*A[i]
    addsd   %xmm10, %xmm12        # + A[i][j][k-1]
    mulsd   %xmm15, %xmm12        # *0.125

    # B[i][j][k] = A[i][j][k] + sum
    addsd   %xmm4, %xmm0
    addsd   %xmm8, %xmm0
    addsd   %xmm12, %xmm0
    movsd   %xmm0, (%r3,%rax)  # store to B

    inc     %rbp
    cmp     %rbx, %rbp
    jl      .Lk_loop_B

.Lnext_j_B:
    inc     %r9
    jmp     .Lj_loop_B

.Lnext_i_B:
    # restore r8 for i loop
    mov     %r8, %r8
    inc     %r8
    jmp     .Li_loop_B

.Lstep2_start:
    # ======================
    # Step 2: A from B
    # ======================
    xor     %r8, %r8
.Li_loop_A:
    cmp     %rbx, %r8
    jge     .Lnext_tstep

    # row base pointers for B
    mov     %r8, %rax
    imul    %r11, %rax
    lea     (%r13,%rax,8), %rsi   # B + i*n^2*8

    lea     -1(%r8), %rax
    imul    %r11, %rax
    lea     (%r13,%rax,8), %rdi   # B + (i-1)*n^2*8

    lea     1(%r8), %rax
    imul    %r11, %rax
    lea     (%r13,%rax,8), %rdx   # B + (i+1)*n^2*8

    mov     %r8, %rax
    imul    %r11, %rax
    lea     (%r12,%rax,8), %rcx   # A + i*n^2*8

    xor     %r9, %r9
.Lj_loop_A:
    cmp     %rbx, %r9
    jge     .Lnext_i_A

    # row offsets for j
    mov     %r9, %rax
    imul    %r15, %rax
    shl     $3, %rax

    lea     (%rsi,%rax), %r0   # B[i][j]
    lea     (%rdi,%rax), %r1   # B[i-1][j]
    lea     (%rdx,%rax), %r2   # B[i+1][j]
    lea     (%rcx,%rax), %r3   # A[i][j]

    # j-1 and j+1
    mov     %r9, %rax
    sub     $1, %rax
    imul    %r15, %rax
    shl     $3, %rax
    lea     (%rsi,%rax), %r11     # B[i][j-1]

    mov     %r9, %rax
    add     $1, %rax
    imul    %r15, %rax
    shl     $3, %rax
    lea     (%rsi,%rax), %r8      # B[i][j+1]

    xor     %rbp, %rbp
.Lk_loop_A:
    cmp     %rbx, %rbp
    jge     .Lnext_j_A

    mov     %rbp, %rax
    shl     $3, %rax

    movsd   (%r0,%rax), %xmm0    # B[i][j][k]
    movsd   (%r1,%rax), %xmm1    # B[i-1][j][k]
    movsd   (%r2,%rax), %xmm2    # B[i+1][j][k]

    # term1
    movsd   %xmm0, %xmm3
    addsd   %xmm0, %xmm3
    movsd   %xmm2, %xmm4
    subsd   %xmm3, %xmm4
    addsd   %xmm1, %xmm4
    mulsd   %xmm15, %xmm4

    # term2
    movsd   (%r11,%rax), %xmm5    # B[i][j-1][k]
    movsd   (%r8,%rax), %xmm6     # B[i][j+1][k]

    movsd   %xmm0, %xmm7
    addsd   %xmm0, %xmm7
    movsd   %xmm6, %xmm8
    subsd   %xmm7, %xmm8
    addsd   %xmm5, %xmm8
    mulsd   %xmm15, %xmm8

    # term3
    movsd   8(%r0,%rax), %xmm9    # B[i][j][k+1]
    movsd   -8(%r0,%rax), %xmm10  # B[i][j][k-1]

    movsd   %xmm0, %xmm11
    addsd   %xmm0, %xmm11
    movsd   %xmm9, %xmm12
    subsd   %xmm11, %xmm12
    addsd   %xmm10, %xmm12
    mulsd   %xmm15, %xmm12

    # A[i][j][k] = B[i][j][k] + sum
    addsd   %xmm4, %xmm0
    addsd   %xmm8, %xmm0
    addsd   %xmm12, %xmm0
    movsd   %xmm0, (%r3,%rax)  # store to A

    inc     %rbp
    cmp     %rbx, %rbp
    jl      .Lk_loop_A

.Lnext_j_A:
    inc     %r9
    jmp     .Lj_loop_A

.Lnext_i_A:
    inc     %r8
    jmp     .Li_loop_A

.Lnext_tstep:
    inc     %r10
    jmp     .Ltstep_loop

.Ldone:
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
