# jacobi1d(long tsteps, long n, double *A, double *B)
# System V x86-64, GNU assembler, AT&T syntax.
#
# Repeat tsteps times:
#   B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0   for 1 <= i <= n-2
#   A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0   for 1 <= i <= n-2
# Elements 0 and n-1 of both arrays are never written.
#
# The B update uses the fully updated B before the A update runs.
# Sum is grouped as ((A[i-1] + A[i]) + A[i+1]) and then divided by 3.0.
# Only 8-byte scalar loads/stores are used, so no access can ever
# fall outside the array bounds.

    .text
    .globl  jacobi1d
    .p2align 4
jacobi1d:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13

    mov     %rdi, %r12              # r12 = tsteps (time loop counter)
    mov     %rsi, %r13
    mov     %rdx, %rbx              # rbx = A
    mov     %rcx, %rbp              # rbp = B
    sub     $2, %r13                # r13 = m = number of interior elements (n-2), >= 1

    movsd   .Lthree(%rip), %xmm15   # xmm15 = 3.0

.Ltime_step:
    # ------------------------------------------------------------
    # Phase 1: B[1..n-2] = (A[k] + A[k+1] + A[k+2]) / 3.0, k = i-1
    # ------------------------------------------------------------
    mov     %rbx, %r8               # r8 = &A[i-1] (prev element), i starts at 1
    lea     8(%rbp), %r10           # r10 = &B[i]
    mov     %r13, %r11              # r11 = remaining interior elements

.LB_vec:
    cmp     $4, %r11
    jb      .LB_tail
    # element i=k+1: reads A[k], A[k+1], A[k+2] at 0,8,16(%r8)
    movsd   0(%r8),  %xmm1
    addsd   8(%r8),  %xmm1
    addsd   16(%r8), %xmm1
    # element i=k+2: reads A[k+1], A[k+2], A[k+3] at 8,16,24(%r8)
    movsd   8(%r8),  %xmm2
    addsd   16(%r8), %xmm2
    addsd   24(%r8), %xmm2
    # element i=k+3: reads A[k+2], A[k+3], A[k+4] at 16,24,32(%r8)
    movsd   16(%r8), %xmm3
    addsd   24(%r8), %xmm3
    addsd   32(%r8), %xmm3
    # element i=k+4: reads A[k+3], A[k+4], A[k+5] at 24,32,40(%r8)
    movsd   24(%r8), %xmm4
    addsd   32(%r8), %xmm4
    addsd   40(%r8), %xmm4
    divsd   %xmm15, %xmm1
    divsd   %xmm15, %xmm2
    divsd   %xmm15, %xmm3
    divsd   %xmm15, %xmm4
    movsd   %xmm1, 0(%r10)
    movsd   %xmm2, 8(%r10)
    movsd   %xmm3, 16(%r10)
    movsd   %xmm4, 24(%r10)
    add     $32, %r8
    add     $32, %r10
    sub     $4, %r11
    jmp     .LB_vec

.LB_tail:
    test    %r11, %r11
    jz      .LB_done
    movsd   (%r8),  %xmm1
    addsd   8(%r8),  %xmm1
    addsd   16(%r8), %xmm1
    divsd   %xmm15, %xmm1
    movsd   %xmm1, (%r10)
    add     $8, %r8
    add     $8, %r10
    dec     %r11
    jmp     .LB_tail
.LB_done:

    # ------------------------------------------------------------
    # Phase 2: A[1..n-2] = (B[k] + B[k+1] + B[k+2]) / 3.0, k = i-1
    # ------------------------------------------------------------
    mov     %rbp, %r8               # r8 = &B[i-1] (prev element), i starts at 1
    lea     8(%rbx), %r10           # r10 = &A[i]
    mov     %r13, %r11

.LA_vec:
    cmp     $4, %r11
    jb      .LA_tail
    movsd   0(%r8),  %xmm1
    addsd   8(%r8),  %xmm1
    addsd   16(%r8), %xmm1
    movsd   8(%r8),  %xmm2
    addsd   16(%r8), %xmm2
    addsd   24(%r8), %xmm2
    movsd   16(%r8), %xmm3
    addsd   24(%r8), %xmm3
    addsd   32(%r8), %xmm3
    movsd   24(%r8), %xmm4
    addsd   32(%r8), %xmm4
    addsd   40(%r8), %xmm4
    divsd   %xmm15, %xmm1
    divsd   %xmm15, %xmm2
    divsd   %xmm15, %xmm3
    divsd   %xmm15, %xmm4
    movsd   %xmm1, 0(%r10)
    movsd   %xmm2, 8(%r10)
    movsd   %xmm3, 16(%r10)
    movsd   %xmm4, 24(%r10)
    add     $32, %r8
    add     $32, %r10
    sub     $4, %r11
    jmp     .LA_vec

.LA_tail:
    test    %r11, %r11
    jz      .LA_done
    movsd   (%r8),  %xmm1
    addsd   8(%r8),  %xmm1
    addsd   16(%r8), %xmm1
    divsd   %xmm15, %xmm1
    movsd   %xmm1, (%r10)
    add     $8, %r8
    add     $8, %r10
    dec     %r11
    jmp     .LA_tail
.LA_done:

    dec     %r12
    jnz     .Ltime_step

    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .section .rodata
    .p2align 3
.Lthree:
    .double 3.0
