    .text
    .globl jacobi2d
    .type jacobi2d, @function

# void jacobi2d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

jacobi2d:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # rbx = tsteps, r12 = n, r13 = A, r14 = B
    mov     %rdi, %rbx
    mov     %rsi, %r12
    mov     %rdx, %r13
    mov     %rcx, %r14

    # r15 = interior n-2
    mov     %r12, %r15
    sub     $2, %r15

    # r8 = n * 8 (row stride in bytes)
    mov     %r12, %r8
    shl     $3, %r8

    xor     %r9, %r9          # step counter
step_loop:
    cmp     %rbx, %r9
    jge     done

    # Compute B from A
    # r10 = row index (1 to n-2)
    mov     $1, %r10
B_rows:
    cmp     %r15, %r10        # compare with n-2
    jge     B_done

    # r11 = column index (1 to n-2)
    mov     $1, %r11
B_cols:
    cmp     %r15, %r11
    jge     B_next_row

    # Compute B[i][j] = 0.2 * (A[i][j] + A[i][j-1] + A[i][j+1] + A[i+1][j] + A[i-1][j])
    # Address calculations:
    # A[i][j]   = A + i*r8 + j*8
    # A[i][j-1] = A + i*r8 + (j-1)*8
    # A[i][j+1] = A + i*r8 + (j+1)*8
    # A[i-1][j] = A + (i-1)*r8 + j*8
    # A[i+1][j] = A + (i+1)*r8 + j*8

    # Calculate offset for A[i][j]
    mov     %r10, %rax
    imul    %r12, %rax          # i*n
    add     %r11, %rax          # i*n + j
    shl     $3, %rax            # (i*n + j)*8

    movsd   (%r13,%rax), %xmm0      # A[i][j]
    movsd   -8(%r13,%rax), %xmm1    # A[i][j-1]
    addsd   %xmm1, %xmm0
    movsd   8(%r13,%rax), %xmm1     # A[i][j+1]
    addsd   %xmm1, %xmm0
    
    # A[i-1][j] = A + (i-1)*n*8 + j*8 = A + i*n*8 + j*8 - n*8 = A + rax - r8
    movsd   -8(%r13,%rax), %xmm2    # dummy to not overwrite
    mov     %rax, %rcx
    sub     %r8, %rcx
    movsd   (%r13,%rcx), %xmm1      # A[i-1][j]
    addsd   %xmm1, %xmm0
    
    # A[i+1][j] = A + (i+1)*n*8 + j*8 = A + i*n*8 + j*8 + n*8 = A + rax + r8
    add     %r8, %rax
    movsd   (%r13,%rax), %xmm1      # A[i+1][j]
    addsd   %xmm1, %xmm0
    sub     %r8, %rax               # restore rax to i*n+j offset

    mulsd   .L5(%rip), %xmm0    # * 0.2
    movsd   %xmm0, (%r14,%rax)  # B[i][j]

    inc     %r11
    jmp     B_cols
B_next_row:
    inc     %r10
    jmp     B_rows
B_done:

    # Compute A from B
    # r10 = row index
    mov     $1, %r10
A_rows:
    cmp     %r15, %r10
    jge     A_done

    mov     $1, %r11
A_cols:
    cmp     %r15, %r11
    jge     A_next_row

    # Compute A[i][j] = 0.2 * (B[i][j] + B[i][j-1] + B[i][j+1] + B[i+1][j] + B[i-1][j])
    # Same pattern as above but with B
    mov     %r10, %rax
    imul    %r12, %rax          # i*n
    add     %r11, %rax          # i*n + j
    shl     $3, %rax            # (i*n + j)*8

    movsd   (%r14,%rax), %xmm0      # B[i][j]
    movsd   -8(%r14,%rax), %xmm1    # B[i][j-1]
    addsd   %xmm1, %xmm0
    movsd   8(%r14,%rax), %xmm1     # B[i][j+1]
    addsd   %xmm1, %xmm0
    
    # B[i-1][j]
    mov     %rax, %rcx
    sub     %r8, %rcx
    movsd   (%r14,%rcx), %xmm1      # B[i-1][j]
    addsd   %xmm1, %xmm0
    
    # B[i+1][j]
    add     %r8, %rax
    movsd   (%r14,%rax), %xmm1      # B[i+1][j]
    addsd   %xmm1, %xmm0
    sub     %r8, %rax               # restore

    mulsd   .L5(%rip), %xmm0
    movsd   %xmm0, (%r13,%rax)  # A[i][j]

    inc     %r11
    jmp     A_cols
A_next_row:
    inc     %r10
    jmp     A_rows
A_done:

    inc     %r9
    jmp     step_loop

done:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .section .rodata
    .align 8
.L5:
    .double 0.2

    .text
    .size jacobi2d, .-jacobi2d
