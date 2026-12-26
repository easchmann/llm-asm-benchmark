# heat3d: 3D heat-equation stencil, x86-64 SysV, GNU as (AT&T), SSE2 only.
#
# void heat3d(long tsteps, long n, double *A, double *B)
#
# The sweep count is 2*tsteps. Each sweep reads src and writes dst, then the
# two pointers are swapped, so the sequence is A->B, B->A, A->B, ... which
# matches the reference (the last sweep writes A). The k-dimension is processed
# two doubles at a time with packed SSE2, with a scalar tail. Each output is
# computed with the same operation order as the C expression:
#   ((T1 + T2) + T3) + A[i,j,k], with Tx = 0.125 * ((+ - 2c) + -)
# so results should match the reference bit for bit.

    .text
    .globl heat3d
    .type heat3d, @function

heat3d:
    test    %rdi, %rdi
    jle     .Lret

    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $16, %rsp               # local: [rsp] = n-1

    # Sweep counter and base pointers
    mov     %rdi, %r11
    add     %r11, %r11              # r11 = 2*tsteps
    mov     %rdx, %r9               # r9 = src (A)
    mov     %rcx, %r10              # r10 = dst (B)

    lea     -1(%rsi), %rax
    mov     %rax, (%rsp)            # bound = n-1

    # Strides in bytes
    mov     %rsi, %rax
    shl     $3, %rax                # row = n*8
    mov     %rax, %r13              # r13 = +row
    neg     %rax
    mov     %rax, %r15              # r15 = -row
    mov     %rsi, %rax
    imul    %rsi, %rax              # n*n
    shl     $3, %rax                # plane = n*n*8
    mov     %rax, %r12              # r12 = +plane
    neg     %rax
    mov     %rax, %r14              # r14 = -plane

    movsd   .Lc125(%rip), %xmm14    # xmm14 = {0.125, 0.125}
    unpcklpd %xmm14, %xmm14

.Lsweep:
    test    %r11, %r11
    jz      .Ldone
    dec     %r11

    mov     $1, %rdi                # i = 1
.Li:
    cmp     (%rsp), %rdi
    jge     .Li_end

    # rcx = &src(i,1,1), rdx = &dst(i,1,1)
    mov     %rdi, %rcx
    imul    %r12, %rcx
    add     %r9, %rcx
    add     %r13, %rcx
    add     $8, %rcx

    mov     %rdi, %rdx
    imul    %r12, %rdx
    add     %r10, %rdx
    add     %r13, %rdx
    add     $8, %rdx

    mov     $1, %rsi                # j = 1
.Lj:
    cmp     (%rsp), %rsi
    jge     .Lj_end

    mov     %rcx, %rbx              # src cursor at k = 1
    mov     %rdx, %rbp              # dst cursor at k = 1
    mov     (%rsp), %r8
    dec     %r8                     # n-2
    shl     $3, %r8
    add     %rcx, %r8               # end pointer: k = n-1 (exclusive)

    # ---- packed loop: two k values per iteration ----
.Lk2:
    lea     16(%rbx), %rax
    cmp     %r8, %rax
    ja      .Lk1

    movupd  (%rbx), %xmm0           # c = A(i,j,k..k+1)
    movapd  %xmm0, %xmm1
    addpd   %xmm0, %xmm1            # 2c

    movupd  (%rbx,%r12), %xmm2      # A(i+1)
    subpd   %xmm1, %xmm2
    movupd  (%rbx,%r14), %xmm3      # A(i-1)
    addpd   %xmm3, %xmm2
    mulpd   %xmm14, %xmm2           # T1

    movupd  (%rbx,%r13), %xmm4      # A(j+1)
    subpd   %xmm1, %xmm4
    movupd  (%rbx,%r15), %xmm3      # A(j-1)
    addpd   %xmm3, %xmm4
    mulpd   %xmm14, %xmm4           # T2

    addpd   %xmm4, %xmm2            # T1 + T2

    movupd  8(%rbx), %xmm5          # A(k+1)
    subpd   %xmm1, %xmm5
    movupd  -8(%rbx), %xmm3         # A(k-1)
    addpd   %xmm3, %xmm5
    mulpd   %xmm14, %xmm5           # T3

    addpd   %xmm5, %xmm2            # (T1 + T2) + T3
    addpd   %xmm0, %xmm2            # + A(i,j,k)
    movupd  %xmm2, (%rbp)

    add     $16, %rbx
    add     $16, %rbp
    jmp     .Lk2

    # ---- scalar tail: at most one remaining k ----
.Lk1:
    cmp     %r8, %rbx
    jae     .Lk_done

    movsd   (%rbx), %xmm0
    movapd  %xmm0, %xmm1
    addsd   %xmm0, %xmm1            # 2c

    movsd   (%rbx,%r12), %xmm2
    subsd   %xmm1, %xmm2
    movsd   (%rbx,%r14), %xmm3
    addsd   %xmm3, %xmm2
    mulsd   %xmm14, %xmm2

    movsd   (%rbx,%r13), %xmm4
    subsd   %xmm1, %xmm4
    movsd   (%rbx,%r15), %xmm3
    addsd   %xmm3, %xmm4
    mulsd   %xmm14, %xmm4

    addsd   %xmm4, %xmm2

    movsd   8(%rbx), %xmm5
    subsd   %xmm1, %xmm5
    movsd   -8(%rbx), %xmm3
    addsd   %xmm3, %xmm5
    mulsd   %xmm14, %xmm5

    addsd   %xmm5, %xmm2
    addsd   %xmm0, %xmm2
    movsd   %xmm2, (%rbp)

.Lk_done:
    add     %r13, %rcx
    add     %r13, %rdx
    inc     %rsi
    jmp     .Lj

.Lj_end:
    inc     %rdi
    jmp     .Li

.Li_end:
    xchg    %r9, %r10               # swap src and dst for next sweep
    jmp     .Lsweep

.Ldone:
    add     $16, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
.Lret:
    ret

    .size heat3d, .-heat3d

    .section .rodata
    .align 8
.Lc125:
    .double 0.125

    .section .note.GNU-stack,"",@progbits
