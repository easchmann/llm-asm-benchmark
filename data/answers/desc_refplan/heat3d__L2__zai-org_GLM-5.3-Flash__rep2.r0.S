# void heat3d(long tsteps, long n, double *A, double *B)
# GNU assembler, AT&T syntax, x86-64 System V.
#
# Runs tsteps full steps; each full step is two half-steps:
#   B = stencil(A), then A = stencil(B)  (pointers swapped each half-step).
# Only interior elements 1 <= i,j,k <= n-2 are written; boundaries untouched.

    .text
    .globl  heat3d
    .type   heat3d, @function
heat3d:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $24, %rsp               # rsp now 16-byte aligned

    # rdi = number of half-steps = 2 * tsteps
    add     %rdi, %rdi

    # r15 = 8*n*n : byte size of one i-plane
    mov     %rsi, %rax
    imul    %rax, %rax
    shl     $3, %rax
    mov     %rax, %r15

    # [rsp+16] = n-2   (last interior index)
    # [rsp+8]  = 1 + ((n-2) & ~3)  (end of the vector part over k)
    # [rsp]    = n-1   (scalar-loop exclusive bound over k)
    lea     -2(%rsi), %rax
    mov     %rax, 16(%rsp)
    and     $-4, %rax
    lea     1(%rax), %rax
    mov     %rax, 8(%rsp)
    mov     %rsi, (%rsp)
    decq    (%rsp)

    # ymm15 = 0.125 broadcast
    vbroadcastsd .LC0(%rip), %ymm15

.Lhalf:
    # rdx = source array base, rcx = destination array base
    mov     $1, %r8                 # i = 1
.Li_loop:
    cmp     16(%rsp), %r8           # i > n-2 ?
    jg      .Li_done

    mov     $1, %r9                 # j = 1
.Lj_loop:
    cmp     16(%rsp), %r9           # j > n-2 ?
    jg      .Lj_done

    # rax = byte offset of line (i, j, 0) = 8 * ((i*n + j)*n)
    mov     %r8, %rax
    imul    %rsi, %rax
    add     %r9, %rax
    imul    %rsi, %rax
    shl     $3, %rax

    # r14 = destination line (dst base + offset)
    lea     (%rcx,%rax), %r14
    # rax = source line (src base + offset)
    add     %rdx, %rax

    mov     %rsi, %r10
    shl     $3, %r10                # 8*n : byte size of one j-row
    mov     %rax, %rbx
    sub     %r15, %rbx              # line (i-1, j)
    mov     %rax, %rbp
    add     %r15, %rbp              # line (i+1, j)
    mov     %rax, %r12
    sub     %r10, %r12              # line (i, j-1)
    mov     %rax, %r13
    add     %r10, %r13              # line (i, j+1)

    mov     8(%rsp), %r11           # vector-part end over k

    mov     $1, %r10                # k = 1

    # ---------- vectorized k loop: k in [1, r11), step 4 ----------
.Lk_vec:
    cmp     %r11, %r10
    jge     .Lk_scalar

    vmovupd (%rax,%r10,8), %ymm0            # c = A(i,j,k..k+3)
    vmovupd (%rbx,%r10,8), %ymm1            # A(i-1)
    vmovupd (%rbp,%r10,8), %ymm2            # A(i+1)
    vaddpd  %ymm2, %ymm1, %ymm1             # A(i-1)+A(i+1)
    vaddpd  %ymm0, %ymm0, %ymm2             # 2c
    vsubpd  %ymm2, %ymm1, %ymm1             # d_i
    vmovupd (%r12,%r10,8), %ymm3            # A(j-1)
    vmovupd (%r13,%r10,8), %ymm4            # A(j+1)
    vaddpd  %ymm4, %ymm3, %ymm3
    vsubpd  %ymm2, %ymm3, %ymm3             # d_j
    vmovupd 8(%rax,%r10,8), %ymm4           # A(k+1)
    vmovupd -8(%rax,%r10,8), %ymm5          # A(k-1)
    vaddpd  %ymm5, %ymm4, %ymm4
    vsubpd  %ymm2, %ymm4, %ymm4             # d_k
    vaddpd  %ymm3, %ymm1, %ymm1             # d_i + d_j
    vaddpd  %ymm4, %ymm1, %ymm1             # + d_k
    vmulpd  %ymm15, %ymm1, %ymm1            # * 0.125
    vaddpd  %ymm0, %ymm1, %ymm1             # + c
    vmovupd %ymm1, (%r14,%r10,8)

    add     $4, %r10
    jmp     .Lk_vec

    # ---------- scalar k loop: k in [r10, n-1) ----------
.Lk_scalar:
    cmp     (%rsp), %r10            # k >= n-1 ?
    jge     .Lk_done

    vmovsd  (%rax,%r10,8), %xmm0            # c
    vaddsd  %xmm0, %xmm0, %xmm1             # 2c
    vmovsd  (%rbx,%r10,8), %xmm3            # A(i-1)
    vaddsd  (%rbp,%r10,8), %xmm3, %xmm3     # + A(i+1)
    vsubsd  %xmm1, %xmm3, %xmm3             # d_i
    vmovsd  (%r12,%r10,8), %xmm4            # A(j-1)
    vaddsd  (%r13,%r10,8), %xmm4, %xmm4     # + A(j+1)
    vsubsd  %xmm1, %xmm4, %xmm4             # d_j
    vmovsd  8(%rax,%r10,8), %xmm5           # A(k+1)
    vaddsd  -8(%rax,%r10,8), %xmm5, %xmm5   # + A(k-1)
    vsubsd  %xmm1, %xmm5, %xmm5             # d_k
    vaddsd  %xmm4, %xmm3, %xmm3             # d_i + d_j
    vaddsd  %xmm5, %xmm3, %xmm3             # + d_k
    vmulsd  %xmm15, %xmm3, %xmm3            # * 0.125
    vaddsd  %xmm0, %xmm3, %xmm3             # + c
    vmovsd  %xmm3, (%r14,%r10,8)

    inc     %r10
    jmp     .Lk_scalar

.Lk_done:
    inc     %r9
    jmp     .Lj_loop
.Lj_done:
    inc     %r8
    jmp     .Li_loop
.Li_done:
    xchg    %rdx, %rcx              # swap source/destination arrays
    dec     %rdi
    jnz     .Lhalf

    add     $24, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    vzeroupper
    ret

    .section .rodata
    .align 8
.LC0:
    .double 0.125
