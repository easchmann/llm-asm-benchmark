# -----------------------------------------------------------------------------
# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
#   A: m x n row-major, x: n, y: n output, tmp: m scratch
# -----------------------------------------------------------------------------

    .text
    .globl  atax
    .type   atax, @function

atax:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $8, %rsp                # alignment

    # Arguments:
    # rdi = m
    # rsi = n
    # rdx = A
    # rcx = x
    # r8  = y
    # r9  = tmp

    mov     %rdi, %r12              # m
    mov     %rsi, %r13              # n
    mov     %rdx, %r14              # A
    mov     %rcx, %r15              # x
    mov     %r9, %rbx               # tmp

    # -------------------------------------------------------------
    # Step 1: tmp[i] = sum_j A[i*n + j] * x[j]   (i = 0..m-1)
    # -------------------------------------------------------------
    xor     %r10, %r10              # i = 0
.Ltmp_loop_i:
    cmp     %r12, %r10
    jge     .Ltmp_done

    vxorpd  %ymm0, %ymm0, %ymm0     # sum = 0 for this row

    mov     %r14, %rax              # row base
    imul    %r13, %rax              # i*n (use separate reg for index)
    add     %r14, %rax              # A + i*n

    xor     %r11, %r11              # j = 0
    xor     %ecx, %ecx              # will use rcx for offset

.Ltmp_loop_j:
    cmp     %r13, %r11
    jge     .Ltmp_accum_done

    # handle 4 doubles at a time safely
    lea     (%rax,%r11,8), %rcx     # &A[i*n + j]
    vmovupd (%rcx), %ymm1
    vmovupd (%r15,%r11,8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    add     $4, %r11
    cmp     %r13, %r11
    jl      .Ltmp_loop_j

    # Handle remaining 0..3 elements scalar
    mov     %r11, %r9               # current j
    sub     %r13, %r9               # j - n
    jge     .Ltmp_accum_done        # if j >= n, done

    # j is now in [n-3, n-1] range — compute start index
    mov     %r13, %rcx
    sub     $4, %rcx                # last full block start
    mov     %rcx, %r9               # start index
    neg     %r9                     # -(start) for loop

.Ltmp_scalar_rem:
    cmp     %r13, %r9
    jge     .Ltmp_accum_done
    mov     %r9, %rax
    imul    %r13, %rax              # i*n (use i from r10)
    add     %r9, %rax
    lea     (%r14,%rax,8), %rcx     # &A[i*n + j]
    vmovsd  (%rcx), %xmm1
    vmovsd  (%r15,%r9,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    inc     %r9
    jmp     .Ltmp_scalar_rem

.Ltmp_accum_done:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%rbx,%r10,8)    # tmp[i] = sum

    inc     %r10
    jmp     .Ltmp_loop_i

.Ltmp_done:

    # -------------------------------------------------------------
    # Step 2: y[j] = sum_i A[i*n + j] * tmp[i]   (j = 0..n-1)
    # -------------------------------------------------------------
    xor     %r10, %r10              # j = 0
.Ly_loop_j:
    cmp     %r13, %r10
    jge     .Ldone

    vxorpd  %ymm0, %ymm0, %ymm0     # sum = 0

    xor     %r11, %r11              # i = 0
.Ly_loop_i:
    cmp     %r12, %r11
    jge     .Ly_accum_done

    # A[i*n + j] * tmp[i]
    mov     %r11, %rax
    imul    %r13, %rax
    add     %r10, %rax
    lea     (%r14,%rax,8), %rcx     # &A[i*n + j]
    vmovsd  (%rcx), %xmm1
    vmovsd  (%rbx,%r11,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    inc     %r11
    jmp     .Ly_loop_i

.Ly_accum_done:
    vmovsd  %xmm0, (%r8,%r10,8)     # y[j] = sum

    inc     %r10
    jmp     .Ly_loop_j

.Ldone:
    add     $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

.size   atax, .-atax
