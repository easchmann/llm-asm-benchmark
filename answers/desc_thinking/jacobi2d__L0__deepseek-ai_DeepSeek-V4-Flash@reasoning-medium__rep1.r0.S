.text
.globl jacobi2d
.type jacobi2d, @function

# void jacobi2d(long tsteps, long n, double *A, double *B)
# System V AMD64 calling convention
# rdi = tsteps, rsi = n, rdx = A, rcx = B

jacobi2d:
    # Save callee-saved registers
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Move arguments to callee-saved registers (preserve across t-loop)
    mov     %rdi, %r12          # r12 = tsteps
    mov     %rsi, %r13          # r13 = n
    mov     %rdx, %r14          # r14 = A
    mov     %rcx, %r15          # r15 = B

    # r11 = n - 2 (number of interior rows/columns)
    lea     -2(%r13), %r11

    # Outer loop over tsteps
    jmp     .Ltloop_test

.Ltloop_body:
    # --------------------------------------
    # Pass 1: B = 0.2 * (A[i][j] + A[i][j-1] + A[i][j+1]
    #                    + A[i+1][j] + A[i-1][j])
    # --------------------------------------
    mov     $1, %r8             # i = 1
.Lpass1_i_loop:
    cmp     %r11, %r8
    jg      .Lpass1_i_done

    # rax = i * n
    mov     %r8, %rax
    imul    %r13, %rax

    # j loop (j = 1 .. n-2)
    mov     $1, %rcx            # j = 1
.Lpass1_j_loop:
    cmp     %r11, %rcx
    jg      .Lpass1_j_done

    # rdx = i*n + j  (index for B store and A center)
    mov     %rax, %rdx
    add     %rcx, %rdx

    # Load A[i*n+j] into xmm0
    mov     %r14, %rdi          # A base
    movsd   (%rdi,%rdx,8), %xmm0

    # Add A[i*n+j-1]
    lea     -1(%rdx), %rsi
    movsd   (%rdi,%rsi,8), %xmm1
    addsd   %xmm1, %xmm0

    # Add A[i*n+j+1]
    lea     1(%rdx), %rsi
    movsd   (%rdi,%rsi,8), %xmm1
    addsd   %xmm1, %xmm0

    # Add A[(i-1)*n + j]
    mov     %r8, %rsi
    dec     %rsi                # i-1
    imul    %r13, %rsi
    add     %rcx, %rsi
    movsd   (%rdi,%rsi,8), %xmm1
    addsd   %xmm1, %xmm0

    # Add A[(i+1)*n + j]
    mov     %r8, %rsi
    inc     %rsi                # i+1
    imul    %r13, %rsi
    add     %rcx, %rsi
    movsd   (%rdi,%rsi,8), %xmm1
    addsd   %xmm1, %xmm0

    # Multiply by 0.2 and store to B[i*n+j]
    mulsd   .Lpoint_two(%rip), %xmm0
    mov     %r15, %rdi          # B base
    movsd   %xmm0, (%rdi,%rdx,8)

    inc     %rcx
    jmp     .Lpass1_j_loop
.Lpass1_j_done:
    inc     %r8
    jmp     .Lpass1_i_loop
.Lpass1_i_done:

    # --------------------------------------
    # Pass 2: A = 0.2 * (B[i][j] + B[i][j-1] + B[i][j+1]
    #                    + B[i+1][j] + B[i-1][j])
    # --------------------------------------
    mov     $1, %r8             # i = 1
.Lpass2_i_loop:
    cmp     %r11, %r8
    jg      .Lpass2_i_done

    # rax = i * n
    mov     %r8, %rax
    imul    %r13, %rax

    # j loop
    mov     $1, %rcx            # j = 1
.Lpass2_j_loop:
    cmp     %r11, %rcx
    jg      .Lpass2_j_done

    # rdx = i*n + j
    mov     %rax, %rdx
    add     %rcx, %rdx

    # Load B[i*n+j]
    mov     %r15, %rdi          # B base
    movsd   (%rdi,%rdx,8), %xmm0

    # Add B[i*n+j-1]
    mov     %rdx, %rsi
    dec     %rsi
    movsd   (%rdi,%rsi,8), %xmm1
    addsd   %xmm1, %xmm0

    # Add B[i*n+j+1]
    add     $2, %rsi            # rsi now = i*n+j+1
    movsd   (%rdi,%rsi,8), %xmm1
    addsd   %xmm1, %xmm0

    # Add B[(i-1)*n + j]
    mov     %r8, %rsi
    dec     %rsi
    imul    %r13, %rsi
    add     %rcx, %rsi
    movsd   (%rdi,%rsi,8), %xmm1
    addsd   %xmm1, %xmm0

    # Add B[(i+1)*n + j]
    mov     %r8, %rsi
    inc     %rsi
    imul    %r13, %rsi
    add     %rcx, %rsi
    movsd   (%rdi,%rsi,8), %xmm1
    addsd   %xmm1, %xmm0

    # Multiply by 0.2 and store to A[i*n+j]
    mulsd   .Lpoint_two(%rip), %xmm0
    mov     %r14, %rdi          # A base
    mov     %rax, %rdx          # recompute i*n
    add     %rcx, %rdx          # + j
    movsd   %xmm0, (%rdi,%rdx,8)

    inc     %rcx
    jmp     .Lpass2_j_loop
.Lpass2_j_done:
    inc     %r8
    jmp     .Lpass2_i_loop
.Lpass2_i_done:

    # End of one tstep
    dec     %r12
.Ltloop_test:
    test    %r12, %r12
    jnz     .Ltloop_body

    # Restore callee-saved registers
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

.section .rodata
.align 8
.Lpoint_two:
    .double 0.2

.size jacobi2d, .-jacobi2d
