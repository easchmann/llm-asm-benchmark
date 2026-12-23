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
    # prologue
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # save params
    mov     %rdi, %r12          # tsteps
    mov     %rsi, %r13          # n
    mov     %rdx, %r14          # A
    mov     %rcx, %r15          # B

    # n must be >= 3, interior = 1 .. n-2
    # We will handle interior rows 1 .. n-2 and columns 1 .. n-2

    # constants
    vbroadcastsd    .Lfive_inv(%rip), %ymm15     # 0.2 in all lanes

    # loop over tsteps
.Ltstep_loop:
    test    %r12, %r12
    jz      .Ldone
    dec     %r12

    # ------------------------------------------------------------
    # B[i][j] = 0.2 * (A[i][j] + A[i][j-1] + A[i][j+1] +
    #                  A[i+1][j] + A[i-1][j])
    # for i = 1 .. n-2,  j = 1 .. n-2
    # ------------------------------------------------------------

    mov     $1, %rbx            # i = 1
.Li_B:
    cmp     %r13, %rbx
    jge     .Ldone_B

    # base pointers for row i and i-1, i+1
    mov     %rbx, %rax
    imul    %r13, %rax          # i*n
    lea     (%r14,%rax,8), %r8  # A[i][0]
    lea     (%r15,%rax,8), %r9  # B[i][0]

    lea     -8(%r8), %r10       # A[i][-1] (j-1), but we only start j=1 so okay
    lea     8(%r8), %r11        # A[i][1] (j+1)

    # compute row i-1 base
    mov     %rbx, %rax
    sub     $1, %rax
    imul    %r13, %rax
    lea     (%r14,%rax,8), %rsi # A[i-1][0]

    # compute row i+1 base
    mov     %rbx, %rax
    add     $1, %rax
    imul    %r13, %rax
    lea     (%r14,%rax,8), %rdi # A[i+1][0]

    # j = 1 .. n-2
    mov     $1, %rcx            # j
.Lj_B:
    cmp     %r13, %rcx
    jge     .Lnext_i_B

    # load A[i][j], A[i][j-1], A[i][j+1], A[i-1][j], A[i+1][j]
    movsd   (%r8,%rcx,8), %xmm0
    movsd   (%r10,%rcx,8), %xmm1
    movsd   (%r11,%rcx,8), %xmm2
    movsd   (%rsi,%rcx,8), %xmm3
    movsd   (%rdi,%rcx,8), %xmm4

    # sum
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0

    # multiply by 0.2
    vmulsd  %xmm15, %xmm0, %xmm0

    # store to B[i][j]
    movsd   %xmm0, (%r9,%rcx,8)

    inc     %rcx
    jmp     .Lj_B

.Lnext_i_B:
    inc     %rbx
    jmp     .Li_B

.Ldone_B:

    # ------------------------------------------------------------
    # A[i][j] = 0.2 * (B[i][j] + B[i][j-1] + B[i][j+1] +
    #                  B[i+1][j] + B[i-1][j])
    # for i = 1 .. n-2,  j = 1 .. n-2
    # ------------------------------------------------------------

    mov     $1, %rbx            # i = 1
.Li_A:
    cmp     %r13, %rbx
    jge     .Ldone_A

    # base pointers for row i and i-1, i+1
    mov     %rbx, %rax
    imul    %r13, %rax          # i*n
    lea     (%r15,%rax,8), %r8  # B[i][0]
    lea     (%r14,%rax,8), %r9  # A[i][0]

    lea     -8(%r8), %r10       # B[i][-1]
    lea     8(%r8), %r11        # B[i][1]

    # row i-1 base
    mov     %rbx, %rax
    sub     $1, %rax
    imul    %r13, %rax
    lea     (%r15,%rax,8), %rsi # B[i-1][0]

    # row i+1 base
    mov     %rbx, %rax
    add     $1, %rax
    imul    %r13, %rax
    lea     (%r15,%rax,8), %rdi # B[i+1][0]

    mov     $1, %rcx            # j
.Lj_A:
    cmp     %r13, %rcx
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
    # epilogue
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
    .size   jacobi2d, .-jacobi2d
