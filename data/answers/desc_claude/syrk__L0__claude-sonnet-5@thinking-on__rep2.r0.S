    .text
    .globl syrk
    .type syrk, @function

# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
# Arguments (SysV AMD64):
#   rdi = n
#   rsi = m
#   xmm0 = alpha
#   xmm1 = beta
#   rdx = C
#   rcx = A
#
# Register usage inside:
#   r12 = n
#   r13 = m
#   r14 = C base
#   r15 = A base
#   rax = i
#   rbx = j
#   rcx = k
#   r9  = &C[i*n]
#   r11 = &A[i*m]
#   r8  = &A[j*m]  (advanced by m*8 each j iteration)
#   xmm3 = alpha * A[i*m+k]

syrk:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r12      # n
    mov     %rsi, %r13      # m
    mov     %rdx, %r14      # C
    mov     %rcx, %r15      # A

    xor     %rax, %rax      # i = 0

.i_loop:
    cmp     %r12, %rax
    jge     .done

    # r9 = &C[i*n]
    mov     %rax, %r8
    imul    %r12, %r8
    lea     (%r14,%r8,8), %r9

    # r11 = &A[i*m]
    mov     %rax, %r10
    imul    %r13, %r10
    lea     (%r15,%r10,8), %r11

    # Step 1: C[i*n+j] *= beta, for j = 0..i
    xor     %rbx, %rbx
.scale_loop:
    cmp     %rax, %rbx
    jg      .scale_done
    movsd   (%r9,%rbx,8), %xmm2
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, (%r9,%rbx,8)
    inc     %rbx
    jmp     .scale_loop
.scale_done:

    # Step 2: for k = 0..m-1, for j = 0..i:
    #   C[i*n+j] += alpha * A[i*m+k] * A[j*m+k]
    xor     %rcx, %rcx      # k = 0
.k_loop:
    cmp     %r13, %rcx
    jge     .k_done

    movsd   (%r11,%rcx,8), %xmm3   # A[i*m+k]
    mulsd   %xmm0, %xmm3           # alpha * A[i*m+k]

    xor     %rbx, %rbx             # j = 0
    mov     %r15, %r8              # r8 = &A[0*m + 0] (A base)
.j_loop:
    cmp     %rax, %rbx
    jg      .j_done

    movsd   (%r8,%rcx,8), %xmm4    # A[j*m+k]
    mulsd   %xmm3, %xmm4           # alpha * A[i*m+k] * A[j*m+k]
    addsd   (%r9,%rbx,8), %xmm4
    movsd   %xmm4, (%r9,%rbx,8)

    inc     %rbx
    lea     (%r8,%r13,8), %r8      # advance to &A[(j+1)*m]
    jmp     .j_loop
.j_done:

    inc     %rcx
    jmp     .k_loop
.k_done:

    inc     %rax
    jmp     .i_loop

.done:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size syrk, .-syrk
