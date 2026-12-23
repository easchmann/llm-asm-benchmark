    .text
    .globl lu
    .type lu, @function

# long lu(long n, double *A, long *ipiv)
# rdi = n, rsi = A, rdx = ipiv

lu:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r8          # n
    mov     %rsi, %r9          # A
    mov     %rdx, %r10         # ipiv
    xor     %eax, %eax         # info = 0

    test    %r8, %r8
    jle     .Ldone

    lea     0(,%r8,8), %r11    # row stride in bytes = n*8

    xor     %rbx, %rbx         # k = 0

.Lk_loop:
    # ----- pivot search -----
    # rcx = &A[k*n + k]
    mov     %rbx, %rcx
    imul    %r11, %rcx         # k*n*8
    add     %r9, %rcx          # &A[k*n]
    mov     %rcx, %r14         # r14 = &A[k*n]  (row k base)
    lea     (%rcx,%rbx,8), %rcx  # &A[k*n+k]

    mov     %rbx, %r12         # p = k
    vmovsd  (%rcx), %xmm0
    vandpd  .Labsmask(%rip), %xmm0, %xmm0   # best = |A[k*n+k]|

    lea     1(%rbx), %r13      # i = k+1
    mov     %rcx, %r15         # ptr = &A[i*n+k] running
.Lpiv_loop:
    cmp     %r8, %r13
    jge     .Lpiv_done
    add     %r11, %r15
    vmovsd  (%r15), %xmm1
    vandpd  .Labsmask(%rip), %xmm1, %xmm1
    vcmpsd  $0x1e, %xmm0, %xmm1, %xmm2      # xmm1 > xmm0 (ordered, signaling-ish)
    vmovmskpd %xmm2, %edi
    test    $1, %edi
    je      .Lpiv_next
    vmovapd %xmm1, %xmm0
    mov     %r13, %r12
.Lpiv_next:
    inc     %r13
    jmp     .Lpiv_loop
.Lpiv_done:

    mov     %r12, (%r10,%rbx,8)      # ipiv[k] = p

    # r13 = &A[p*n]
    mov     %r12, %r13
    imul    %r11, %r13
    add     %r9, %r13                # &A[p*n]

    vxorpd  %xmm3, %xmm3, %xmm3
    vmovsd  (%r13,%rbx,8), %xmm4     # A[p*n+k]
    vucomisd %xmm3, %xmm4
    jp      .Lnonzero                # NaN -> treat as != 0
    je      .Lzero_pivot

.Lnonzero:
    cmp     %rbx, %r12
    je      .Lnoswap
    # swap rows k and p, full length n
    xor     %rdi, %rdi
.Lswap_loop:
    cmp     %r8, %rdi
    jge     .Lnoswap
    vmovsd  (%r14,%rdi,8), %xmm0
    vmovsd  (%r13,%rdi,8), %xmm1
    vmovsd  %xmm1, (%r14,%rdi,8)
    vmovsd  %xmm0, (%r13,%rdi,8)
    inc     %rdi
    jmp     .Lswap_loop
.Lnoswap:

    # scale column k below diagonal: A[i*n+k] /= A[k*n+k]
    vmovsd  (%r14,%rbx,8), %xmm5     # pivot value (after swap)
    lea     1(%rbx), %rdi            # i = k+1
    mov     %r14, %r15
    lea     (%r15,%rbx,8), %r15      # &A[k*n+k]
.Lscale_loop:
    cmp     %r8, %rdi
    jge     .Lscale_done
    add     %r11, %r15
    vmovsd  (%r15), %xmm0
    vdivsd  %xmm5, %xmm0, %xmm0
    vmovsd  %xmm0, (%r15)
    inc     %rdi
    jmp     .Lscale_loop
.Lscale_done:
    jmp     .Lupdate

.Lzero_pivot:
    test    %rax, %rax
    jne     .Lupdate
    lea     1(%rbx), %rax            # info = k+1

.Lupdate:
    # trailing submatrix update
    # for i = k+1 .. n-1:
    #   l = A[i*n+k]
    #   for j = k+1 .. n-1: A[i*n+j] -= l * A[k*n+j]
    lea     1(%rbx), %r12            # i
    cmp     %r8, %r12
    jge     .Lk_next

    mov     %r8, %r13
    sub     %r12, %r13               # count = n - (k+1)
    # row k pointer at column k+1
    lea     (%r14,%r12,8), %rcx      # &A[k*n + k+1]   (rcx = krow_j)

    mov     %r12, %r15
    imul    %r11, %r15
    add     %r9, %r15                # &A[i*n]  for i = k+1

.Li_loop:
    vbroadcastsd (%r15,%rbx,8), %ymm7   # l = A[i*n+k]
    lea     (%r15,%r12,8), %rdi         # &A[i*n + k+1]
    mov     %rcx, %rsi                  # &A[k*n + k+1]
    mov     %r13, %rdx                  # remaining j count

.Lj_vec:
    cmp     $4, %rdx
    jl      .Lj_tail
    vmovupd (%rsi), %ymm1
    vmovupd (%rdi), %ymm2
    vmulpd  %ymm7, %ymm1, %ymm1
    vsubpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rdi)
    add     $32, %rsi
    add     $32, %rdi
    sub     $4, %rdx
    jmp     .Lj_vec

.Lj_tail:
    test    %rdx, %rdx
    jle     .Li_next
    vmovsd  (%rsi), %xmm1
    vmovsd  (%rdi), %xmm2
    vmulsd  %xmm7, %xmm1, %xmm1
    vsubsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%rdi)
    add     $8, %rsi
    add     $8, %rdi
    dec     %rdx
    jmp     .Lj_tail

.Li_next:
    add     %r11, %r15
    inc     %r12
    cmp     %r8, %r12
    jl      .Li_loop

.Lk_next:
    inc     %rbx
    cmp     %r8, %rbx
    jl      .Lk_loop

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size lu, .-lu

    .section .rodata
    .align 16
.Labsmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff

    .section .note.GNU-stack,"",@progbits
