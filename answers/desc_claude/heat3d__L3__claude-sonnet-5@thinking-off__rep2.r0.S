# void heat3d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Repeats tsteps times: stencil A->B, then stencil B->A.
# Only interior points (1 <= i,j,k <= n-2) are updated; boundaries untouched.
# index(i,j,k) = (i*n + j)*n + k
#
# Internal helper computes one stencil pass from src to dst for given n.
# Uses SSE2 scalar double arithmetic (safe for any n, including small ones).

    .text
    .globl heat3d
    .type heat3d, @function

# ---------------------------------------------------------------
# void stencil_pass(double *src, double *dst, long n)
# rdi = src, rsi = dst, rdx = n
# Computes interior points of dst from src; boundary of dst untouched
# (we simply never write i=0,n-1 / j=0,n-1 / k=0,n-1).
# ---------------------------------------------------------------
stencil_pass:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rbp

    mov     %rdi, %r8         # r8 = src
    mov     %rsi, %r9         # r9 = dst
    mov     %rdx, %r10        # r10 = n

    cmp     $3, %r10
    jl      .Lsp_ret          # n < 3: no interior points

    mov     %r10, %r11
    imul    %r10, %r11        # r11 = n*n  (stride for i)

    movsd   .Lc0125(%rip), %xmm15   # constant 0.125

    mov     $1, %r12          # i = 1
.Lsp_i_loop:
    mov     %r10, %rax
    sub     $1, %rax          # n-1
    cmp     %rax, %r12
    jge     .Lsp_i_done

    # base_i = i * n*n
    mov     %r12, %rbx
    imul    %r11, %rbx        # rbx = i*n*n

    mov     $1, %r13          # j = 1
.Lsp_j_loop:
    mov     %r10, %rax
    sub     $1, %rax
    cmp     %rax, %r13
    jge     .Lsp_j_done

    # base_ij = base_i + j*n
    mov     %r13, %rcx
    imul    %r10, %rcx
    add     %rbx, %rcx        # rcx = (i*n+j)*n = base index for k=0

    mov     $1, %r14          # k = 1
.Lsp_k_loop:
    mov     %r10, %rax
    sub     $1, %rax
    cmp     %rax, %r14
    jge     .Lsp_k_done

    # idx = base_ij + k
    lea     (%rcx, %r14), %rbp   # rbp = flat index of (i,j,k)

    # center value: src[idx]
    movsd   (%r8, %rbp, 8), %xmm0

    # center *2
    movsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1        # xmm1 = 2*center

    # k-1, k+1 : idx-1, idx+1
    lea     -1(%rbp), %rax
    movsd   (%r8, %rax, 8), %xmm2    # src[i,j,k-1]
    lea     1(%rbp), %rax
    addsd   (%r8, %rax, 8), %xmm2    # + src[i,j,k+1]
    subsd   %xmm1, %xmm2             # (k-1)+(k+1) - 2*center
    movsd   %xmm2, %xmm4             # accumulate axis sums in xmm4

    # j-1, j+1: idx-n, idx+n
    mov     %rbp, %rax
    sub     %r10, %rax
    movsd   (%r8, %rax, 8), %xmm2
    mov     %rbp, %rax
    add     %r10, %rax
    addsd   (%r8, %rax, 8), %xmm2
    subsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm4

    # i-1, i+1: idx-n*n, idx+n*n
    mov     %rbp, %rax
    sub     %r11, %rax
    movsd   (%r8, %rax, 8), %xmm2
    mov     %rbp, %rax
    add     %r11, %rax
    addsd   (%r8, %rax, 8), %xmm2
    subsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm4

    # result = center + 0.125 * xmm4
    mulsd   %xmm15, %xmm4
    addsd   %xmm4, %xmm0

    movsd   %xmm0, (%r9, %rbp, 8)

    inc     %r14
    jmp     .Lsp_k_loop
.Lsp_k_done:

    inc     %r13
    jmp     .Lsp_j_loop
.Lsp_j_done:

    inc     %r12
    jmp     .Lsp_i_loop
.Lsp_i_done:

.Lsp_ret:
    pop     %rbp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
    .size stencil_pass, .-stencil_pass

    .section .rodata
    .align 8
.Lc0125:
    .double 0.125

    .text
# ---------------------------------------------------------------
# void heat3d(long tsteps, long n, double *A, double *B)
# ---------------------------------------------------------------
heat3d:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $8, %rsp          # keep 16-byte alignment (6 pushes=48, +8 = 56; entry had rsp%16==8 after call push of return addr, so total offset: let's just ensure alignment generically with padding)

    mov     %rdi, %r12        # r12 = tsteps
    mov     %rsi, %r13        # r13 = n
    mov     %rdx, %r14        # r14 = A
    mov     %rcx, %r15        # r15 = B

    test    %r12, %r12
    jle     .Lh_done
    cmp     $3, %r13
    jl      .Lh_done

.Lh_loop:
    test    %r12, %r12
    jle     .Lh_done

    # Pass 1: A -> B
    mov     %r14, %rdi
    mov     %r15, %rsi
    mov     %r13, %rdx
    call    stencil_pass

    # Pass 2: B -> A
    mov     %r15, %rdi
    mov     %r14, %rsi
    mov     %r13, %rdx
    call    stencil_pass

    dec     %r12
    jmp     .Lh_loop

.Lh_done:
    add     $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size heat3d, .-heat3d
