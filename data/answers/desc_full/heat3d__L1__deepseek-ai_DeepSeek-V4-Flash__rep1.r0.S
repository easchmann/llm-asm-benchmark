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
    imul    %rsi, %rsi
    mov     %rsi, -32(%rbp)    # n2

    # interior loop bounds: 1 to n-2 (inclusive)
    # We'll use offset calculation carefully
    lea     -2(%rsi), %rcx     # n-2 for inner loops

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
    imul    -56(%rbp), %r15, %rax   # i*n
    add     %r13, %rax              # i*n + j
    imul    -56(%rbp), %rax, %rax   # (i*n+j)*n
    mov     %rax, -24(%rbp)         # base offset

    # k loop: 1 to n-2
    mov     $1, %rbx           # k = 1
    mov     -56(%rbp), %r11    # n
    sub     $2, %r11           # n-2

.Lk_loop_B:
    cmp     %r11, %rbx
    jg      .Lnext_j_B

    # Compute B[base + k]
    mov     -24(%rbp), %rax
    add     %rbx, %rax
    lea     0(,%rax,8), %rax
    add     -40(%rbp), %rax   # B pointer

    # Load A values for (i,j,k)
    # A[i][j][k] at offset (i*n+j)*n + k
    mov     -24(%rbp), %rcx
    lea     (%rcx,%rbx), %rdx   # offset for A[i][j][k]
    lea     0(,%rdx,8), %rdx
    add     -48(%rbp), %rdx    # A pointer

    movsd   (%rdx), %xmm0      # A[i][j][k]

    # A[i+1][j][k]
    mov     -56(%rbp), %r8
    imul    %r8, %r8           # n^2
    add     %r8, %rdx          # offset += n^2 for i+1
    movsd   (%rdx), %xmm1      # A[i+1][j][k]

    # A[i-1][j][k]
    sub     %r8, %rdx          
    sub     %r8, %rdx          # back to i-1
    movsd   (%rdx), %xmm2      # A[i-1][j][k]

    # A[i][j+1][k] = offset + n
    add     %r8, %rdx          # back to i
    mov     -56(%rbp), %r9
    add     %r9, %rdx          # + n for j+1
    movsd   (%rdx), %xmm3      # A[i][j+1][k]

    # A[i][j-1][k] = offset - n
    sub     %r9, %rdx
    sub     %r9, %rdx          # -n for j-1
    movsd   (%rdx), %xmm4      # A[i][j-1][k]

    # A[i][j][k+1] = offset + 1
    sub     %r9, %rdx          # back to original
    mov     -24(%rbp), %r10
    lea     (%r10,%rbx), %rdx   # original offset
    lea     0(,%rdx,8), %rdx
    add     -48(%rbp), %rdx
    movsd   (%rdx), %xmm5      # A[i][j][k] (reload)
    add     $8, %rdx
    movsd   (%rdx), %xmm6      # A[i][j][k+1]
    sub     $16, %rdx
    movsd   (%rdx), %xmm7      # A[i][j][k-1]

    # Now compute:
    # B = A + 0.125*(A[i+1] - 2A + A[i-1]) 
    #   + 0.125*(A[j+1] - 2A + A[j-1])
    #   + 0.125*(A[k+1] - 2A + A[k-1])
    # = A * (1 - 0.75) + 0.125*(A[i+1]+A[i-1]+A[j+1]+A[j-1]+A[k+1]+A[k-1])
    # = 0.25*A + 0.125*sum_neighbors

    movsd   .Lc125(%rip), %xmm2
    mulsd   %xmm0, %xmm2       # 0.125*A

    # A[i+1] + A[i-1]
    addsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm2       # 2*0.125*A[i+1]? No we need sum * 0.125
    # Better approach: sum neighbors, multiply by 0.125, add 0.25*A

    movapd  %xmm0, %xmm1       # copy A
    mulsd   .Lc25(%rip), %xmm1 # 0.25*A

    movapd  %xmm6, %xmm2       # A[k+1]
    addsd   %xmm7, %xmm2       # + A[k-1]
    addsd   %xmm3, %xmm2       # + A[j+1]
    addsd   %xmm4, %xmm2       # + A[j-1]
    addsd   %xmm5, %xmm2       # + A[i+1]
    addsd   %xmm4, %xmm2       # + A[i-1] (reuse xmm4)
    mulsd   .Lc125(%rip), %xmm2
    addsd   %xmm1, %xmm2

    movsd   %xmm2, (%rax)      # B[base+k] = result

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
    # (same structure but swap A and B)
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
    imul    -56(%rbp), %r15, %rax
    add     %r13, %rax
    imul    -56(%rbp), %rax, %rax
    mov     %rax, -24(%rbp)

    # k loop
    mov     $1, %rbx
    mov     -56(%rbp), %r11
    sub     $2, %r11

.Lk_loop_A:
    cmp     %r11, %rbx
    jg      .Lnext_j_A

    # A pointer
    mov     -24(%rbp), %rax
    add     %rbx, %rax
    lea     0(,%rax,8), %rax
    add     -48(%rbp), %rax

    # B values at same offset
    mov     -24(%rbp), %rcx
    lea     (%rcx,%rbx), %rdx
    lea     0(,%rdx,8), %rdx
    add     -40(%rbp), %rdx

    movsd   (%rdx), %xmm0      # B[i][j][k]

    # B[i+1][j][k]
    mov     -56(%rbp), %r8
    imul    %r8, %r8
    add     %r8, %rdx
    movsd   (%rdx), %xmm1
    sub     %r8, %rdx
    sub     %r8, %rdx
    movsd   (%rdx), %xmm2
    add     %r8, %rdx
    mov     -56(%rbp), %r9
    add     %r9, %rdx
    movsd   (%rdx), %xmm3
    sub     %r9, %rdx
    sub     %r9, %rdx
    movsd   (%rdx), %xmm4

    # k±1
    sub     %r9, %rdx
    mov     -24(%rbp), %r10
    lea     (%r10,%rbx), %rdx
    lea     0(,%rdx,8), %rdx
    add     -40(%rbp), %rdx
    movsd   (%rdx), %xmm5
    add     $8, %rdx
    movsd   (%rdx), %xmm6
    sub     $16, %rdx
    movsd   (%rdx), %xmm7

    # Compute A = 0.25*B + 0.125*(neighbors)
    movapd  %xmm0, %xmm1
    mulsd   .Lc25(%rip), %xmm1

    movapd  %xmm6, %xmm2
    addsd   %xmm7, %xmm2
    addsd   %xmm3, %xmm2
    addsd   %xmm4, %xmm2
    addsd   %xmm5, %xmm2
    addsd   %xmm4, %xmm2
    mulsd   .Lc125(%rip), %xmm2
    addsd   %xmm1, %xmm2

    movsd   %xmm2, (%rax)      # A[base+k]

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
