# heat3d.S
# void heat3d(long tsteps, long n, double *A, double *B)
# System V AMD64 ABI: rdi=tsteps, rsi=n, rdx=A, rcx=B
#
# Implements the 3D heat stencil update using AVX (4 doubles/iteration)
# with scalar cleanup for the remaining elements along k.

.globl heat3d
.text

# ---------------------------------------------------------------------------
# void heat3d_step(double *src, double *dst, long n)
# For all interior (i,j,k) in [1,n-2]^3:
#   dst[i,j,k] = 0.125*(sum of 6 neighbors - 6*center) + center
# (algebraically identical to the spec's three separate 0.125 terms)
# ---------------------------------------------------------------------------
.type heat3d_step, @function
heat3d_step:
    # Args: rdi=src, rsi=dst, rdx=n
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $8, %rsp            # 6 pushes(48)+retaddr(8)=56, +8 => 64 (16-aligned)

    movq    %rdi, %rbp         # rbp = src   (fixed: whole function)
    movq    %rsi, %r14         # r14 = dst   (fixed: whole function)
    movq    %rdx, %r9          # r9  = n     (fixed: whole function; saved/restored around k*8 scratch use)

    cmp     $3, %r9
    jl      .Lstep_ret

    movq    %r9, %rax
    imulq   %r9, %rax          # rax = n*n
    movq    %rax, %r12
    shlq    $3, %r12           # r12 = n*n*8   (i-stride bytes, fixed)
    movq    %r9, %r13
    shlq    $3, %r13           # r13 = n*8     (j-stride bytes, fixed)

    movq    %r9, %r11
    subq    $1, %r11           # r11 = n-1   (loop bound, exclusive, fixed)

    vbroadcastsd .Lc0125(%rip), %ymm15   # 0.125
    vbroadcastsd .Lc6(%rip), %ymm14      # 6.0
    movsd        .Lc0125(%rip), %xmm13   # scalar 0.125
    movsd        .Lc6(%rip), %xmm12      # scalar 6.0

    movq    $1, %r10           # i = 1  (fixed per i-iter)

.Lstep_i:
    cmp     %r11, %r10
    jge     .Lstep_ret

    movq    $1, %rbx           # j = 1  (fixed per j-iter)

.Lstep_j:
    cmp     %r11, %rbx
    jge     .Lstep_i_next

    # element offset of (i,j,0) = (i*n + j)*n
    movq    %r10, %rax
    imulq   %r9, %rax          # i*n
    addq    %rbx, %rax         # i*n + j
    imulq   %r9, %rax          # (i*n+j)*n

    leaq    (%rbp, %rax, 8), %rcx    # rcx = &src[i,j,0]   (fixed per j-iter)
    leaq    (%r14, %rax, 8), %rdx    # rdx = &dst[i,j,0]   (fixed per j-iter)

    # precompute neighbor row base pointers for this (i,j)
    leaq    (%rcx, %r12), %r8        # r8  = &src[i+1,j,0]
    movq    %rcx, %rsi
    subq    %r12, %rsi               # rsi = &src[i-1,j,0]
    leaq    (%rcx, %r13), %rdi       # rdi = &src[i,j+1,0]
    movq    %rcx, %r15
    subq    %r13, %r15               # r15 = &src[i,j-1,0]

    movq    $1, %rax           # k = 1

.Lstep_k_vec:
    # vector lane valid if k+3 <= n-2  <=>  k+4 <= n-1 (r11)
    pushq   %r9                  # save n
    leaq    4(%rax), %r9
    cmp     %r11, %r9
    jg      .Lstep_k_vec_no

    movq    %rax, %r9            # r9 = k   (n temporarily overwritten; will be restored)
    shlq    $3, %r9              # r9 = k*8

    vmovupd (%rcx, %r9), %ymm0        # center src[i,j,k..k+3]
    vmovupd (%r8, %r9), %ymm1         # src[i+1,j,k..]
    vmovupd (%rsi, %r9), %ymm2        # src[i-1,j,k..]
    vmovupd (%rdi, %r9), %ymm3        # src[i,j+1,k..]
    vmovupd (%r15, %r9), %ymm4        # src[i,j-1,k..]
    vmovupd 8(%rcx, %r9), %ymm5       # src[i,j,k+1..k+4]
    vmovupd -8(%rcx, %r9), %ymm6      # src[i,j,k-1..k+2]

    vaddpd  %ymm1, %ymm2, %ymm7
    vaddpd  %ymm3, %ymm7, %ymm7
    vaddpd  %ymm4, %ymm7, %ymm7
    vaddpd  %ymm5, %ymm7, %ymm7
    vaddpd  %ymm6, %ymm7, %ymm7        # sum of 6 neighbors

    vmulpd  %ymm14, %ymm0, %ymm8       # 6*center
    vsubpd  %ymm8, %ymm7, %ymm7        # neighbors - 6*center
    vmulpd  %ymm15, %ymm7, %ymm7       # *0.125
    vaddpd  %ymm0, %ymm7, %ymm7        # + center

    vmovupd %ymm7, (%rdx, %r9)

    popq    %r9                  # restore n
    addq    $4, %rax
    jmp     .Lstep_k_vec

.Lstep_k_vec_no:
    popq    %r9                  # restore n (discard the k+4 comparison value)
    jmp     .Lstep_k_scalar

.Lstep_k_scalar:
    cmp     %r11, %rax
    jge     .Lstep_k_done

    pushq   %r9                  # save n
    movq    %rax, %r9
    shlq    $3, %r9               # r9 = k*8

    movsd   (%rcx, %r9), %xmm0
    movsd   (%r8, %r9), %xmm1
    movsd   (%rsi, %r9), %xmm2
    movsd   (%rdi, %r9), %xmm3
    movsd   (%r15, %r9), %xmm4
    movsd   8(%rcx, %r9), %xmm5
    movsd   -8(%rcx, %r9), %xmm6

    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1
    addsd   %xmm4, %xmm1
    addsd   %xmm5, %xmm1
    addsd   %xmm6, %xmm1               # sum of 6 neighbors

    movsd   %xmm0, %xmm8
    mulsd   %xmm12, %xmm8              # 6*center
    subsd   %xmm8, %xmm1               # neighbors - 6*center
    mulsd   %xmm13, %xmm1              # *0.125
    addsd   %xmm0, %xmm1               # + center

    movsd   %xmm1, (%rdx, %r9)

    popq    %r9                  # restore n
    incq    %rax
    jmp     .Lstep_k_scalar

.Lstep_k_done:
    incq    %rbx
    jmp     .Lstep_j

.Lstep_i_next:
    incq    %r10
    jmp     .Lstep_i

.Lstep_ret:
    add     $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
.size heat3d_step, .-heat3d_step

# ---------------------------------------------------------------------------
heat3d:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rbp
    sub     $8, %rsp            # align stack to 16 for calls

    cmp     $3, %rsi
    jl      .Lheat_done
    test    %rdi, %rdi
    jle     .Lheat_done

    movq    %rdi, %r12          # r12 = tsteps
    movq    %rsi, %r13          # r13 = n
    movq    %rdx, %r14          # r14 = A
    movq    %rcx, %r15          # r15 = B

.Lheat_tloop:
    movq    %r14, %rdi
    movq    %r15, %rsi
    movq    %r13, %rdx
    call    heat3d_step

    movq    %r15, %rdi
    movq    %r14, %rsi
    movq    %r13, %rdx
    call    heat3d_step

    dec     %r12
    jnz     .Lheat_tloop

.Lheat_done:
    add     $8, %rsp
    pop     %rbp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
.size heat3d, .-heat3d

.section .rodata
.align 32
.Lc0125:
    .double 0.125
.Lc6:
    .double 6.0
