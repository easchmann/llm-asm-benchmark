    .text
    .globl heat3d
    .type heat3d, @function

heat3d:
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $64, %rsp

    # Save arguments
    mov     %rdi, -64(%rbp)    # tsteps
    mov     %rsi, -56(%rbp)    # n
    mov     %rdx, -48(%rbp)    # A
    mov     %rcx, -40(%rbp)    # B

    # n2 = n * n
    mov     %rsi, %rax
    imul    %rax, %rax
    mov     %rax, -32(%rbp)    # n2

    # Main tsteps loop
.Ltsteps:
    mov     -64(%rbp), %rax
    test    %rax, %rax
    jle     .Ldone

    # ========== B[i][j][k] from A ==========
    # i loop: 1 to n-2
    mov     $1, %r15           # i = 1
    mov     -56(%rbp), %r14    # n
    sub     $2, %r14           # n-2

.Li_loop_B:
    cmp     %r14, %r15
    jg      .Ldone_B

    # j loop: 1 to n-2
    mov     $1, %r13           # j = 1
    mov     -56(%rbp), %r12    # n
    sub     $2, %r12           # n-2

.Lj_loop_B:
    cmp     %r12, %r13
    jg      .Lnext_i_B

    # Base offsets for this (i,j)
    mov     -56(%rbp), %rax
    imul    %r15, %rax         # i*n
    add     %r13, %rax         # i*n + j
    imul    -56(%rbp), %rax    # (i*n+j)*n
    mov     %rax, -24(%rbp)    # base offset

    # k loop: 1 to n-2
    mov     $1, %rbx           # k = 1
    mov     -56(%rbp), %r11    # n
    sub     $2, %r11           # n-2

.Lk_loop_B:
    cmp     %r11, %rbx
    jg      .Lnext_j_B

    # Load A values for (i,j,k) - all 7 needed values
    # A[i][j][k] at offset base + k
    mov     -24(%rbp), %rcx
    add     %rbx, %rcx
    lea     0(,%rcx,8), %rcx
    mov     -48(%rbp), %rdx
    add     %rcx, %rdx          # pointer to A[i][j][k]

    movsd   (%rdx), %xmm0       # A[i][j][k]

    # A[i+1][j][k] - offset + n^2
    mov     -32(%rbp), %r8
    mov     %r8, %rax
    shl     $3, %rax
    movsd   (%rdx,%rax), %xmm1  # A[i+1][j][k]

    # A[i-1][j][k] - offset - n^2
    mov     %r8, %rax
    shl     $3, %rax
    sub     %rax, %rdx
    movsd   -8(%rdx), %xmm2     # A[i-1][j][k] (will fix)
    
    # Restore rdx to point to A[i][j][k]
    mov     -24(%rbp), %rcx
    add     %rbx, %rcx
    lea     0(,%rcx,8), %rcx
    mov     -48(%rbp), %rdx
    add     %rcx, %rdx

    # A[i-1][j][k] - offset - n^2
    mov     -32(%rbp), %r8
    mov     %r8, %rax
    shl     $3, %rax
    movsd   (%rdx), %xmm2       # placeholder, will fix

    # We'll rewrite the neighbor loading more simply using explicit pointer arithmetic
    
    # Instead of complex addressing, compute pointers directly
    # Save base pointers
    mov     %rdx, %r10          # r10 = &A[i][j][k]
    
    movsd   (%r10), %xmm0       # A[i][j][k]
    
    # A[i+1][j][k]: + n^2 doubles
    mov     -32(%rbp), %r8      # n^2
    shl     $3, %r8             # n^2 * 8 bytes
    movsd   (%r10,%r8), %xmm1
    
    # A[i-1][j][k]: - n^2 doubles
    movsd   -8(%r10,%r8), %xmm2  # pointer arithmetic: r10 + r8 - 8 is wrong
    # Better: compute address explicitly
    lea     (%r10,%r8), %rax
    sub     $16, %rax            # n^2*8 - 8 = (n^2-1)*8
    movsd   (%rax), %xmm2
    
    # A[i][j+1][k]: + n doubles
    mov     -56(%rbp), %r9      # n
    shl     $3, %r9             # n * 8 bytes
    movsd   (%r10,%r9), %xmm3
    
    # A[i][j-1][k]: - n doubles
    lea     (%r10,%r9), %rax
    sub     $16, %rax
    movsd   (%rax), %xmm4
    
    # A[i][j][k+1]: + 1 double
    movsd   8(%r10), %xmm5
    
    # A[i][j][k-1]: - 1 double
    movsd   -8(%r10), %xmm6

    # Now compute:
    # B = A + 0.125*(A[i+1] - 2A + A[i-1])
    #   + 0.125*(A[j+1] - 2A + A[j-1])
    #   + 0.125*(A[k+1] - 2A + A[k-1])
    # = 0.25*A + 0.125*(A[i+1]+A[i-1]+A[j+1]+A[j-1]+A[k+1]+A[k-1])
    
    movsd   .Lc125(%rip), %xmm7
    mulsd   %xmm0, %xmm7        # xmm7 = 0.125*A (temporary)
    movsd   .Lc25(%rip), %xmm8
    mulsd   %xmm0, %xmm8        # xmm8 = 0.25*A

    # Sum neighbors: A[i+1]+A[i-1]+A[j+1]+A[j-1]+A[k+1]+A[k-1]
    movapd  %xmm1, %xmm9        # xmm9 = A[i+1]
    addsd   %xmm2, %xmm9        # + A[i-1]
    addsd   %xmm3, %xmm9        # + A[j+1]
    addsd   %xmm4, %xmm9        # + A[j-1]
    addsd   %xmm5, %xmm9        # + A[k+1]
    addsd   %xmm6, %xmm9        # + A[k-1]

    mulsd   .Lc125(%rip), %xmm9 # * 0.125
    addsd   %xmm8, %xmm9        # + 0.25*A

    # Store to B[i][j][k]
    mov     -24(%rbp), %rax
    add     %rbx, %rax
    lea     0(,%rax,8), %rax
    mov     -40(%rbp), %rcx
    add     %rax, %rcx
    movsd   %xmm9, (%rcx)

    inc     %rbx
    jmp     .Lk_loop_B

.Lnext_j_B:
    inc     %r13
    jmp     .Lj_loop_B

.Lnext_i_B:
    inc     %r15
    jmp     .Li_loop_B

.Ldone_B:

    # ========== A[i][j][k] from B ==========
    # i loop: 1 to n-2
    mov     $1, %r15
    mov     -56(%rbp), %r14
    sub     $2, %r14

.Li_loop_A:
    cmp     %r14, %r15
    jg      .Ldone_A

    # j loop
    mov     $1, %r13
    mov     -56(%rbp), %r12
    sub     $2, %r12

.Lj_loop_A:
    cmp     %r12, %r13
    jg      .Lnext_i_A

    # base offset
    mov     -56(%rbp), %rax
    imul    %r15, %rax
    add     %r13, %rax
    imul    -56(%rbp), %rax
    mov     %rax, -24(%rbp)

    # k loop
    mov     $1, %rbx
    mov     -56(%rbp), %r11
    sub     $2, %r11

.Lk_loop_A:
    cmp     %r11, %rbx
    jg      .Lnext_j_A

    # Load B values for (i,j,k) - all 7 needed values
    mov     -24(%rbp), %rcx
    add     %rbx, %rcx
    lea     0(,%rcx,8), %rcx
    mov     -40(%rbp), %rdx
    add     %rcx, %rdx          # pointer to B[i][j][k]
    
    mov     %rdx, %r10          # r10 = &B[i][j][k]
    
    movsd   (%r10), %xmm0       # B[i][j][k]
    
    # B[i+1][j][k]: + n^2 doubles
    mov     -32(%rbp), %r8      # n^2
    shl     $3, %r8             # n^2 * 8
    movsd   (%r10,%r8), %xmm1
    
    # B[i-1][j][k]: - n^2 doubles
    lea     (%r10,%r8), %rax
    sub     $16, %rax
    movsd   (%rax), %xmm2
    
    # B[i][j+1][k]: + n doubles
    mov     -56(%rbp), %r9      # n
    shl     $3, %r9
    movsd   (%r10,%r9), %xmm3
    
    # B[i][j-1][k]: - n doubles
    lea     (%r10,%r9), %rax
    sub     $16, %rax
    movsd   (%rax), %xmm4
    
    # B[i][j][k+1]: + 1 double
    movsd   8(%r10), %xmm5
    
    # B[i][j][k-1]: - 1 double
    movsd   -8(%r10), %xmm6

    # Compute A = 0.25*B + 0.125*(neighbors)
    movsd   .Lc25(%rip), %xmm8
    mulsd   %xmm0, %xmm8        # 0.25*B

    # Sum neighbors
    movapd  %xmm1, %xmm9
    addsd   %xmm2, %xmm9
    addsd   %xmm3, %xmm9
    addsd   %xmm4, %xmm9
    addsd   %xmm5, %xmm9
    addsd   %xmm6, %xmm9

    mulsd   .Lc125(%rip), %xmm9 # * 0.125
    addsd   %xmm8, %xmm9        # + 0.25*B

    # Store to A[i][j][k]
    mov     -24(%rbp), %rax
    add     %rbx, %rax
    lea     0(,%rax,8), %rax
    mov     -48(%rbp), %rcx
    add     %rax, %rcx
    movsd   %xmm9, (%rcx)

    inc     %rbx
    jmp     .Lk_loop_A

.Lnext_j_A:
    inc     %r13
    jmp     .Lj_loop_A

.Lnext_i_A:
    inc     %r15
    jmp     .Li_loop_A

.Ldone_A:

    # Decrement tsteps
    decq    -64(%rbp)
    jmp     .Ltsteps

.Ldone:
    # restore registers
    add     $64, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    leave
    ret

    .section .rodata
.Lc125:
    .double 0.125
.Lc25:
    .double 0.25
    .size heat3d, .-heat3d
