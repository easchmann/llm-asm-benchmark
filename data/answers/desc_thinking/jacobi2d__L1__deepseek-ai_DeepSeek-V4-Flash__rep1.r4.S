    .text
    .globl  jacobi2d
    .type   jacobi2d, @function

# void jacobi2d(long tsteps, long n, double *A, double *B)
# Parameters:
#   rdi = tsteps
#   rsi = n
#   rdx = A
#   rcx = B

jacobi2d:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r12          # tsteps
    mov     %rsi, %r13          # n
    mov     %rdx, %r14          # A
    mov     %rcx, %r15          # B

    # compute n-1 into r13? but we need n for address calc.
    # Better to keep n, and use a separate bound register.
    lea     -1(%r13), %rbp      # n-1, use as loop bound (since i,j <= n-2, i.e., i,j < n-1)

    # constants
    movsd   .Lfive_inv(%rip), %xmm15
    vbroadcastsd    %xmm15, %ymm15

.Ltstep_loop:
    test    %r12, %r12
    jz      .Ldone
    dec     %r12

    # B update
    mov     $1, %rbx            # i = 1
.Li_B:
    cmp     %rbp, %rbx          # i < n-1 ?
    jge     .Ldone_B

    # base pointers
    mov     %rbx, %rax
    imul    %r13, %rax
    lea     (%r14,%rax,8), %r8  # A[i][0]
    lea     (%r15,%rax,8), %r9  # B[i][0]
    lea     -8(%r8), %r10       # A[i][-1] (j-1)
    lea     8(%r8), %r11        # A[i][1] (j+1)

    # row i-1
    mov     %rbx, %rax
    sub     $1, %rax
    imul    %r13, %rax
    lea     (%r14,%rax,8), %rsi

    # row i+1
    mov     %rbx, %rax
    add     $1, %rax
    imul    %r13, %rax
    lea     (%r14,%rax,8), %rdi

    mov     $1, %rcx            # j = 1
.Lj_B:
    cmp     %rbp, %rcx          # j < n-1 ?
    jge     .Lnext_i_B

    movsd   (%r8,%rcx,8), %xmm0
    movsd   (%r10,%rcx,8), %xmm1
    movsd   (%r11,%rcx,8), %xmm2
    movsd   (%rsi,%rcx,8), %xmm3
    movsd   (%rdi,%rcx,8), %xmm4

    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0

    vmulsd  %xmm15, %xmm0, %xmm0
    movsd   %xmm0, (%r9,%rcx,8)

    inc     %rcx
    jmp     .Lj_B

.Lnext_i_B:
    inc     %rbx
    jmp     .Li_B
.Ldone_B:

    # A update
    mov     $1, %rbx
.Li_A:
    cmp     %rbp, %rbx
    jge     .Ldone_A

    mov     %rbx, %rax
    imul    %r13, %rax
    lea     (%r15,%rax,8), %r8  # B[i][0]
    lea     (%r14,%rax,8), %r9  # A[i][0]
    lea     -8(%r8), %r10
    lea     8(%r8), %r11

    mov     %rbx, %rax
    sub     $1, %rax
    imul    %r13, %rax
    lea     (%r15,%rax,8), %rsi

    mov     %rbx, %rax
    add     $1, %rax
    imul    %r13, %rax
    lea     (%r15,%rax,8), %rdi

    mov     $1, %rcx
.Lj_A:
    cmp     %rbp, %rcx
    jge     .Lnext_i_A

    movsd   (%r8,%rcx,8), %xmm0
    movsd   (%r10,%rcx,8), %xmm1
    movsd   (%r11,%rcx,8), %xmm2
    movsd   (%rsi,%rcx,8), %xmm3
    movsd   (%rdi,%rcx,8), %xmm4

    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0

    vmulsd  %xmm15, %xmm0, %xmm0
    movsd   %xmm0, (%r9,%rcx,8)

    inc     %rcx
    jmp     .Lj_A

.Lnext_i_A:
    inc     %rbx
    jmp     .Li_A
.Ldone_A:

    jmp     .Ltstep_loop

.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .section .rodata
.align 8
.Lfive_inv:
    .double 0.2
    .section .note.GNU-stack,"",@progbits
