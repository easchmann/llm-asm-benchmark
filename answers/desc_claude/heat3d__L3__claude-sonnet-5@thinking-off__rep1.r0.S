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
# ---------------------------------------------------------------
.p2align 4
heat3d_sweep:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $8, %rsp          # 6 pushes (48) + 8 = 56, + 8 retaddr = 64 (16-aligned)

    movq    %rdi, %r14        # r14 = src base pointer
    movq    %rsi, %r15        # r15 = dst base pointer
    movq    %rdx, %r8         # r8  = n

    cmpq    $3, %r8
    jl      .Lsw_ret          # nothing interior if n < 3

    # n2 = n*n (elements)
    movq    %r8, %r9
    imulq   %r8, %r9

    # i-stride in bytes = n*n*8
    movq    %r9, %r12
    shlq    $3, %r12
    # j-stride in bytes = n*8
    movq    %r8, %r13
    shlq    $3, %r13

    # upper bound (exclusive) for i, j, k loops = n-1
    movq    %r8, %rbx
    subq    $1, %rbx

    movq    $1, %r10          # i = 1
.Lsw_i_loop:
    cmpq    %rbx, %r10
    jge     .Lsw_ret

    movq    $1, %r11          # j = 1
.Lsw_j_loop:
    cmpq    %rbx, %r11
    jge     .Lsw_i_next

    # idx = (i*n + j)*n   -> element index of (i,j,0)
    movq    %r10, %rax
    imulq   %r8, %rax
    addq    %r11, %rax
    imulq   %r8, %rax

    leaq    (%r14,%rax,8), %rcx    # rcx = &src[i][j][0]
    leaq    (%r15,%rax,8), %rdx    # rdx = &dst[i][j][0]

    leaq    (%rcx,%r12), %rsi      # rsi = &src[i+1][j][0]
    movq    %rcx, %rdi
    subq    %r12, %rdi             # rdi = &src[i-1][j][0]
    leaq    (%rcx,%r13), %r9       # r9  = &src[i][j+1][0]
    movq    %rcx, %rbp
    subq    %r13, %rbp             # rbp = &src[i][j-1][0]

    movq    $1, %rax               # k = 1
.Lsw_k_loop:
    cmpq    %rbx, %rax
    jge     .Lsw_j_next

    movsd   (%rcx,%rax,8), %xmm0        # center
    movsd   (%rsi,%rax,8), %xmm1        # i+1
    movsd   (%rdi,%rax,8), %xmm2        # i-1
    movsd   (%r9,%rax,8), %xmm3         # j+1
    movsd   (%rbp,%rax,8), %xmm4        # j-1

    leaq    -1(%rax), %r8              # k-1   (safe: n is not needed again this call since
                                        #  r8 was already consumed into r12/r13/rbx)
    movsd   (%rcx,%r8,8), %xmm5         # k-1
    leaq    1(%rax), %r8
    movsd   (%rcx,%r8,8), %xmm6         # k+1

    movapd  %xmm1, %xmm7
    addsd   %xmm2, %xmm7
    addsd   %xmm3, %xmm7
    addsd   %xmm4, %xmm7
    addsd   %xmm5, %xmm7
    addsd   %xmm6, %xmm7

    movsd   %xmm0, %xmm8
    mulsd   heat3d_six(%rip), %xmm8
    subsd   %xmm8, %xmm7

    mulsd   heat3d_eighth(%rip), %xmm7
    addsd   %xmm0, %xmm7

    movsd   %xmm7, (%rdx,%rax,8)

    incq    %rax
    jmp     .Lsw_k_loop

.Lsw_j_next:
    incq    %r11
    jmp     .Lsw_j_loop

.Lsw_i_next:
    incq    %r10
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
