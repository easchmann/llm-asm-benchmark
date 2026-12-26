    .text
    .globl jacobi2d
    .type jacobi2d, @function

# Function: void jacobi2d(long tsteps, long n, double *A, double *B)
# rdi: tsteps
# rsi: n
# rdx: A
# rcx: B

jacobi2d:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    # Stack is 48 (pushes) + 8 (ret) = 56 bytes. Align to 16 by pushing once more.
    subq    $8, %rsp

    # Allocate scalar constants on stack if needed, or use .rodata
    # We use .rodata
    
    movq    %rdi, %r15          # r15 = tsteps
    movq    %rsi, %r12          # r12 = n
    movq    %rdx, %r13          # r13 = A
    movq    %rcx, %r14          # r14 = B

    testq   %r15, %r15
    jle     .Lepilogue
    cmpq    $3, %r12
    jl      .Lepilogue

    # Constants
    vbroadcastsd .LC02(%rip), %ymm15   # ymm15 = 0.2
    vbroadcastsd .LC05(%rip), %ymm14   # ymm14 = 0.5 (for rounding scalar loop logic if needed, or unused)

    movq    %r12, %r10          # r10 = n (permanent)
    movq    %r12, %r11
    subq    $1, %r11            # r11 = n-1 (permanent)
    
    leaq    (%r10,%r10,2), %rdx # rdx = 3*n
    # We will calculate row pointers incrementally

.Ltime_loop:
    # ---------------- PHASE 1: A -> B ----------------
    
    movq    $1, %r8             # i = 1
.Lp1_row_loop:
    cmpq    %r11, %r8
    jge     .Lp1_done

    # Pointers setup for row i
    # Row base offset = i * n * 8
    movq    %r8, %rax
    imulq   %r10, %rax          # rax = i * n
    leaq    (%rax, %rax, 1), %rax # rax = rax * 2 ? No, indices are just i*n
    movq    %r8, %rax
    imulq   %r10, %rax          # rax = i * n
    
    leaq    (%r13, %rax, 8), %rsi # rsi = &A[i][0]  (Row Current)
    leaq    8(%rsi), %r9        # r9  = &A[i][1]   (A_cur)
    
    decq    %rax                # (i-1)*n
    leaq    (%r13, %rax, 8), %rdi
    addq    $8, %rdi            # rdi = &A[i-1][1] (A_up)
    
    addq    $2, %rax            # (i+1)*n (since rax was (i-1)*n)
    leaq    (%r13, %rax, 8), %rbp
    addq    $8, %rbp            # rbp = &A[i+1][1] (A_down)
    
    # B destination
    subq    $1, %rax            # rax back to i*n
    leaq    (%r14, %rax, 8), %rbx
    addq    $8, %rbx            # rbx = &B[i][1] (B_dst)
    
    # Inner loop j = 1 to n-2
    movq    $1, %rcx            # j = 1
    
.Lp1_col_loop:
    # Check for vector size: need j+3 <= n-2 => j <= n-5
    movq    %r11, %rdx
    subq    $4, %rdx            # rdx = n-5
    cmpq    %rdx, %rcx
    jg      .Lp1_scalar_loop
    
    # Vector step
    # A_cur[j-1] is at (r9 - 8)
    # A_cur[j]   is at (r9)
    # A_cur[j+1] is at (r9 + 8)
    
    vmovupd -8(%r9), %ymm0
    vaddpd  0(%r9), %ymm0, %ymm0
    vaddpd  8(%r9), %ymm0, %ymm0
    vaddpd  0(%rdi), %ymm0, %ymm0
    vaddpd  0(%rbp), %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%rbx)
    
    addq    $4, %rcx
    addq    $32, %r9
    addq    $32, %rdi
    addq    $32, %rbp
    addq    $32, %rbx
    
    cmpq    %r11, %rcx          # j <= n-2
    jbe     .Lp1_col_loop
    jmp     .Lp1_row_loop_next

.Lp1_scalar_loop:
    cmpq    %r11, %rcx
    ja      .Lp1_row_loop_next
    
    movsd   -8(%r9), %xmm0
    addsd   0(%r9), %xmm0
    addsd   8(%r9), %xmm0
    addsd   0(%rdi), %xmm0
    addsd   0(%rbp), %xmm0
    mulsd   .LC02_scalar(%rip), %xmm0
    movsd   %xmm0, (%rbx)
    
    incq    %rcx
    addq    $8, %r9
    addq    $8, %rdi
    addq    $8, %rbp
    addq    $8, %rbx
    jmp     .Lp1_scalar_loop

.Lp1_row_loop_next:
    incq    %r8
    jmp     .Lp1_row_loop

.Lp1_done:

    # ---------------- PHASE 2: B -> A ----------------
    # Similar logic but pointers are B (src) and A (dst)

    movq    $1, %r8             # i = 1
.Lp2_row_loop:
    cmpq    %r11, %r8
    jge     .Lp2_done

    movq    %r8, %rax
    imulq   %r10, %rax          # i * n
    
    leaq    (%r14, %rax, 8), %rsi # B[i]
    addq    $8, %rsi            # &B[i][1]
    
    decq    %rax                # (i-1)*n
    leaq    (%r14, %rax, 8), %rdi
    addq    $8, %rdi            # &B[i-1][1]
    
    addq    $2, %rax            # (i+1)*n
    leaq    (%r14, %rax, 8), %rbp
    addq    $8, %rbp            # &B[i+1][1]
    
    subq    $1, %rax            # i*n
    leaq    (%r13, %rax, 8), %rbx # A[i]
    addq    $8, %rbx            # &A[i][1]
    
    movq    $1, %rcx            # j = 1

.Lp2_col_loop:
    movq    %r11, %rdx
    subq    $4, %rdx
    cmpq    %rdx, %rcx
    jg      .Lp2_scalar_loop
    
    vmovupd -8(%rsi), %ymm0
    vaddpd  0(%rsi), %ymm0, %ymm0
    vaddpd  8(%rsi), %ymm0, %ymm0
    vaddpd  0(%rdi), %ymm0, %ymm0
    vaddpd  0(%rbp), %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%rbx)
    
    addq    $4, %rcx
    addq    $32, %rsi
    addq    $32, %rdi
    addq    $32, %rbp
    addq    $32, %rbx
    
    cmpq    %r11, %rcx
    jbe     .Lp2_col_loop
    jmp     .Lp2_row_loop_next

.Lp2_scalar_loop:
    cmpq    %r11, %rcx
    ja      .Lp2_row_loop_next
    
    movsd   -8(%rsi), %xmm0
    addsd   0(%rsi), %xmm0
    addsd   8(%rsi), %xmm0
    addsd   0(%rdi), %xmm0
    addsd   0(%rbp), %xmm0
    mulsd   .LC02_scalar(%rip), %xmm0
    movsd   %xmm0, (%rbx)
    
    incq    %rcx
    addq    $8, %rsi
    addq    $8, %rdi
    addq    $8, %rbp
    addq    $8, %rbx
    jmp     .Lp2_scalar_loop

.Lp2_row_loop_next:
    incq    %r8
    jmp     .Lp2_row_loop

.Lp2_done:

    decq    %r15
    jnz     .Ltime_loop

.Lepilogue:
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .section .rodata
    .align 8
.LC02:
    .quad 0x3FC999999999999A
.LC02_scalar:
    .double 0.2
.LC05:
    .quad 0x3FE0000000000000
