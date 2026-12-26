# void heat3d(long tsteps, long n, double *A, double *B)
# System V AMD64 ABI: rdi=tsteps, rsi=n, rdx=A, rcx=B
#
# Repeats tsteps times: B = stencil(A); A = stencil(B)
# Interior points only (1 <= i,j,k <= n-2); boundaries untouched.

.globl heat3d
.text

.p2align 4
heat3d:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $8, %rsp          # keep 16-byte stack alignment

    movq    %rdi, %r15        # tsteps
    movq    %rsi, %r14        # n
    movq    %rdx, %r12        # A
    movq    %rcx, %r13        # B

    testq   %r15, %r15
    jle     .Lh_done

.Lh_loop:
    movq    %r12, %rdi
    movq    %r13, %rsi
    movq    %r14, %rdx
    call    heat3d_sweep

    movq    %r13, %rdi
    movq    %r12, %rsi
    movq    %r14, %rdx
    call    heat3d_sweep

    decq    %r15
    jg      .Lh_loop

.Lh_done:
    add     $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

# ---------------------------------------------------------------
# heat3d_sweep(double *src, double *dst, long n)   [internal helper]
# rdi = src, rsi = dst, rdx = n
# dst[i][j][k] = src[i][j][k] + 0.125 *
#     ( src[i-1][j][k] + src[i+1][j][k]
#     + src[i][j-1][k] + src[i][j+1][k]
#     + src[i][j][k-1] + src[i][j][k+1]
#     - 6*src[i][j][k] )
# for 1 <= i,j,k <= n-2.
#
# Register plan (all callee-saved regs preserved via push/pop):
#   r8  = n               (constant for whole call)
#   r9  = n_minus_1 (upper bound, exclusive, for i/j/k loops)
#   r12 = i-stride in bytes = n*n*8
#   r13 = j-stride in bytes = n*8
#   r14 = src base
#   r15 = dst base
#   rbx = i  (loop var)
#   rbp = j  (loop var)
#   loop k uses rax as index; rcx/rdx/rsi/rdi/r10/r11 hold row pointers
# ---------------------------------------------------------------
.p2align 4
heat3d_sweep:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $8, %rsp

    movq    %rdi, %r14        # src base
    movq    %rsi, %r15        # dst base
    movq    %rdx, %r8         # n

    cmpq    $3, %r8
    jl      .Lsw_ret

    movq    %r8, %r9
    subq    $1, %r9           # n-1 (exclusive upper bound)

    # n2 = n*n
    movq    %r8, %r11
    imulq   %r8, %r11

    # i-stride bytes = n2*8
    movq    %r11, %r12
    shlq    $3, %r12
    # j-stride bytes = n*8
    movq    %r8, %r13
    shlq    $3, %r13

    movq    $1, %rbx          # i = 1
.Lsw_i_loop:
    cmpq    %r9, %rbx
    jge     .Lsw_ret

    movq    $1, %rbp          # j = 1
.Lsw_j_loop:
    cmpq    %r9, %rbp
    jge     .Lsw_i_next

    # idx = (i*n + j)*n
    movq    %rbx, %rax
    imulq   %r8, %rax
    addq    %rbp, %rax
    imulq   %r8, %rax

    leaq    (%r14,%rax,8), %rcx    # &src[i][j][0]
    leaq    (%r15,%rax,8), %rdx    # &dst[i][j][0]

    leaq    (%rcx,%r12), %rsi      # &src[i+1][j][0]
    movq    %rcx, %rdi
    subq    %r12, %rdi             # &src[i-1][j][0]
    leaq    (%rcx,%r13), %r10      # &src[i][j+1][0]
    movq    %rcx, %r11
    subq    %r13, %r11             # &src[i][j-1][0]

    movq    $1, %rax               # k = 1
.Lsw_k_loop:
    cmpq    %r9, %rax
    jge     .Lsw_j_next

    movsd   (%rcx,%rax,8), %xmm0        # center
    movsd   (%rsi,%rax,8), %xmm1        # i+1
    movsd   (%rdi,%rax,8), %xmm2        # i-1
    movsd   (%r10,%rax,8), %xmm3        # j+1
    movsd   (%r11,%rax,8), %xmm4        # j-1

    movsd   -8(%rcx,%rax,8), %xmm5      # k-1
    movsd   8(%rcx,%rax,8), %xmm6       # k+1

    addsd   %xmm2, %xmm1
    addsd   %xmm4, %xmm3
    addsd   %xmm6, %xmm5
    addsd   %xmm3, %xmm1
    addsd   %xmm5, %xmm1                # xmm1 = sum of six neighbours

    movapd  %xmm0, %xmm7
    mulsd   heat3d_six(%rip), %xmm7
    subsd   %xmm7, %xmm1
    mulsd   heat3d_eighth(%rip), %xmm1
    addsd   %xmm0, %xmm1

    movsd   %xmm1, (%rdx,%rax,8)

    incq    %rax
    jmp     .Lsw_k_loop

.Lsw_j_next:
    incq    %rbp
    jmp     .Lsw_j_loop

.Lsw_i_next:
    incq    %rbx
    jmp     .Lsw_i_loop

.Lsw_ret:
    add     $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

.section .rodata
.p2align 3
heat3d_six:
    .quad 0x4018000000000000      # 6.0
heat3d_eighth:
    .quad 0x3fc0000000000000      # 0.125
