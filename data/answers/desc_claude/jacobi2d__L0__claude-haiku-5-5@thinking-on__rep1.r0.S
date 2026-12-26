# jacobi2d: x86-64 SysV, GNU as, AT&T syntax
# void jacobi2d(long tsteps, long n, double *A, double *B)
#
# Register use inside the sweep loop:
#   r12 = src matrix base, r13 = dst matrix base (swapped every phase)
#   r14 = n, r9 = row stride in bytes (n*8), rbx = (n-2)*8 (last interior j offset)
#   r11 = n-1 (i upper bound), r10 = i
#   r8  = remaining phases (2*tsteps)
#   rsi = src row i, rdi = dst row i, r15 = src row i-1, rbp = src row i+1
#   rcx = byte offset of j, xmm15 = {0.2, 0.2}

    .text
    .globl jacobi2d
    .type  jacobi2d, @function

jacobi2d:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rsi, %r14                  # n
    mov     %rdx, %r12                  # src = A
    mov     %rcx, %r13                  # dst = B

    mov     %r14, %r9
    shl     $3, %r9                     # r9 = n*8 (row stride)

    lea     -2(%r14), %rbx
    shl     $3, %rbx                    # rbx = (n-2)*8

    lea     -1(%r14), %r11              # r11 = n-1

    movsd   .LC0_02(%rip), %xmm15
    unpcklpd %xmm15, %xmm15             # broadcast 0.2 to both lanes

    mov     %rdi, %r8
    shl     $1, %r8                     # 2*tsteps sweeps (A->B, B->A, ...)
    test    %r8, %r8
    jz      .Lexit

.Lphase:
    mov     $1, %r10                    # i = 1
.Li:
    cmp     %r11, %r10
    jge     .Lidone

    mov     %r10, %rax
    imul    %r9, %rax                   # i*stride
    lea     (%r12,%rax), %rsi           # src row i
    lea     (%r13,%rax), %rdi           # dst row i
    mov     %rsi, %r15
    sub     %r9, %r15                   # src row i-1
    lea     (%rsi,%r9), %rbp            # src row i+1

    mov     $8, %rcx                    # j = 1 (byte offset)

    # ---- packed loop: process j and j+1 while j+1 <= n-2 ----
.Lj2:
    lea     8(%rcx), %rax
    cmp     %rbx, %rax
    ja      .Lj1
    movupd  (%rsi,%rcx), %xmm0          # A[i][j]
    movupd  -8(%rsi,%rcx), %xmm1        # A[i][j-1]
    addpd   %xmm1, %xmm0
    movupd  8(%rsi,%rcx), %xmm1         # A[i][j+1]
    addpd   %xmm1, %xmm0
    movupd  (%rbp,%rcx), %xmm1          # A[i+1][j]
    addpd   %xmm1, %xmm0
    movupd  (%r15,%rcx), %xmm1          # A[i-1][j]
    addpd   %xmm1, %xmm0
    mulpd   %xmm15, %xmm0
    movupd  %xmm0, (%rdi,%rcx)
    add     $16, %rcx
    jmp     .Lj2

    # ---- scalar tail: at most one remaining j ----
.Lj1:
    cmp     %rbx, %rcx
    ja      .Lj_end
    movsd   (%rsi,%rcx), %xmm0
    addsd   -8(%rsi,%rcx), %xmm0
    addsd   8(%rsi,%rcx), %xmm0
    addsd   (%rbp,%rcx), %xmm0
    addsd   (%r15,%rcx), %xmm0
    mulsd   %xmm15, %xmm0
    movsd   %xmm0, (%rdi,%rcx)
    add     $8, %rcx
    jmp     .Lj1

.Lj_end:
    inc     %r10
    jmp     .Li

.Lidone:
    # swap src and dst for the next sweep
    mov     %r12, %rax
    mov     %r13, %r12
    mov     %rax, %r13
    dec     %r8
    jnz     .Lphase

.Lexit:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size   jacobi2d, .-jacobi2d

    .section .rodata
    .align  8
.LC0_02:
    .double 0.2

    .section .note.GNU-stack,"",@progbits
