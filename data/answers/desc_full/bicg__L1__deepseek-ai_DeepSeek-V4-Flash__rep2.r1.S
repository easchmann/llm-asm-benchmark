    .text
    .globl bicg
    .type bicg, @function

# void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
# rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p
# 7th arg r is on stack at rsp+8 (after return address) 

bicg:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $8, %rsp

    mov     %rdi, %rbx          # m
    mov     %rsi, %r12          # n
    mov     %rdx, %r13          # A
    mov     %rcx, %r14          # s
    mov     %r8, %r15           # q
    mov     %r9, %rsi           # p

    mov     16(%rbp), %r8       # r (after 5 pushes + rbp = 16)

    # --- Zero s[0..m-1] ---
    xor     %eax, %eax
    test    %rbx, %rbx
    jz      .Lzero_done
    mov     %rbx, %rcx
    mov     %r14, %rdi
    pxor    %xmm0, %xmm0
.Lzero_loop:
    movsd   %xmm0, (%rdi)
    add     $8, %rdi
    dec     %rcx
    jnz     .Lzero_loop
.Lzero_done:

    # --- Main row loop ---
    test    %r12, %r12
    jz      .Ldone

    xor     %ecx, %ecx          # i = 0
.Lrow_loop:
    # q[i] = sum_j A[i*m+j] * p[j]
    mov     %rbx, %rax
    imul    %rcx, %rax          # i*m
    lea     (%r13,%rax,8), %rdx # row pointer
    mov     %rsi, %r9           # p pointer
    xor     %r10d, %r10d        # j = 0
    xorpd   %xmm0, %xmm0
.Lq_inner:
    movsd   (%rdx), %xmm1
    mulsd   (%r9), %xmm1
    addsd   %xmm1, %xmm0
    add     $8, %rdx
    add     $8, %r9
    inc     %r10
    cmp     %rbx, %r10
    jl      .Lq_inner
    movsd   %xmm0, (%r15,%rcx,8)   # q[i]

    # s[j] += r[i] * A[i][j]
    mov     (%r8,%rcx,8), %xmm2    # r[i]
    mov     %r13, %rax
    imul    %rcx, %rax
    shl     $3, %rax               # (i*m)*8
    lea     (%r13,%rax), %rdx      # A + i*m*8
    mov     %r14, %rdi             # s pointer
    xor     %r10d, %r10d           # j = 0
.Ls_inner:
    movsd   (%rdx), %xmm1
    mulsd   %xmm2, %xmm1
    movsd   (%rdi), %xmm3
    addsd   %xmm1, %xmm3
    movsd   %xmm3, (%rdi)
    add     $8, %rdx
    add     $8, %rdi
    inc     %r10
    cmp     %rbx, %r10
    jl      .Ls_inner

    inc     %rcx
    cmp     %r12, %rcx
    jl      .Lrow_loop

.Ldone:
    add     $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size bicg, .-bicg
