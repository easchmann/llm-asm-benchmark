# heat3d.S -- x86-64 AVX/AVX2 implementation of a 3-D heat stencil
#
# void heat3d(long tsteps, long n, double *A, double *B)
#
# A, B are n x n x n arrays, row-major with k fastest:
#   index(i,j,k) = (i*n + j)*n + k
#
# For each of tsteps steps:
#   B = A + 0.125 * ( (A[i+1]-2A[i]+A[i-1]) + (A[j+1]-2A[i]+A[j-1]) + (A[k+1]-2A[i]+A[k-1]) )  (interior only)
#   A = same formula applied to B, writing back into A (interior only)
#
# Boundary elements (i,j,k == 0 or n-1) are never written.

    .section .rodata
    .align 8
eighth_const:
    .double 0.125

    .section .text
    .globl heat3d
    .type heat3d,@function
heat3d:
    # Save callee-saved registers we use as persistent state.
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Incoming args: rdi=tsteps, rsi=n, rdx=A, rcx=B

    # r13 = 2*tsteps  (each "tstep" is two sweeps: A->B then B->A)
    mov     %rdi, %r13
    add     %r13, %r13

    # rbx = m = n-2  (number of interior points per dimension)
    mov     %rsi, %rbx
    sub     $2, %rbx

    # r8 = istride_bytes = n*n*8
    mov     %rsi, %rax
    imul    %rsi, %rax
    shl     $3, %rax
    mov     %rax, %r8

    # r9 = jstride_bytes = n*8
    lea     (,%rsi,8), %r9

    # r14 = SRC = A, r15 = DST = B
    mov     %rdx, %r14
    mov     %rcx, %r15

    # ymm15 = broadcast(0.125), used for both vector and (via low lane) scalar code
    vbroadcastsd eighth_const(%rip), %ymm15

    test    %r13, %r13
    jle     .Lend

.Lsweep:
    # ptr_i_src/dst = base + istride  -> points at (i=1, j=0, k=0)
    lea     (%r14,%r8), %rdx
    lea     (%r15,%r8), %rcx
    mov     %rbx, %r10              # i_counter = m

.Li_loop:
    test    %r10, %r10
    jle     .Li_done

    # ptr_j_src/dst = ptr_i_* + jstride -> points at (i, j=1, k=0)
    lea     (%rdx,%r9), %rsi
    lea     (%rcx,%r9), %rdi
    mov     %rbx, %r11              # j_counter = m

.Lj_loop:
    test    %r11, %r11
    jle     .Lj_done

    # p/d = ptr_j_* + 8 -> points at (i, j, k=1)
    lea     8(%rsi), %rax
    lea     8(%rdi), %r12
    mov     %rbx, %rbp              # k_counter = m

.Lk_vec:
    cmp     $4, %rbp
    jl      .Lk_tail

    vmovupd (%rax), %ymm0           # center = src[i,j,k..k+3]
    vmovupd (%rax,%r8), %ymm1       # Xp = src[i+1,j,k..]
    sub     %r8, %rax
    vmovupd (%rax), %ymm2           # Xm = src[i-1,j,k..]
    add     %r8, %rax
    vmovupd (%rax,%r9), %ymm3       # Yp = src[i,j+1,k..]
    sub     %r9, %rax
    vmovupd (%rax), %ymm4           # Ym = src[i,j-1,k..]
    add     %r9, %rax
    vmovupd 8(%rax), %ymm5          # Zp = src[i,j,k+1..]
    vmovupd -8(%rax), %ymm6         # Zm = src[i,j,k-1..]

    vaddpd  %ymm0, %ymm0, %ymm7     # twoCenter = 2*center
    vaddpd  %ymm1, %ymm2, %ymm8     # Xp+Xm
    vsubpd  %ymm7, %ymm8, %ymm8     # Di = Xp+Xm-twoCenter
    vaddpd  %ymm3, %ymm4, %ymm9     # Yp+Ym
    vsubpd  %ymm7, %ymm9, %ymm9     # Dj
    vaddpd  %ymm5, %ymm6, %ymm10    # Zp+Zm
    vsubpd  %ymm7, %ymm10, %ymm10   # Dk
    vaddpd  %ymm8, %ymm9, %ymm11    # Di+Dj
    vaddpd  %ymm11, %ymm10, %ymm11  # sum = Di+Dj+Dk
    vmulpd  %ymm15, %ymm11, %ymm11  # scaled = sum*0.125
    vaddpd  %ymm0, %ymm11, %ymm12   # result = center+scaled

    vmovupd %ymm12, (%r12)

    add     $32, %rax
    add     $32, %r12
    sub     $4, %rbp
    jmp     .Lk_vec

.Lk_tail:
    test    %rbp, %rbp
    jle     .Lk_done

    movsd   (%rax), %xmm0
    movsd   (%rax,%r8), %xmm1
    sub     %r8, %rax
    movsd   (%rax), %xmm2
    add     %r8, %rax
    movsd   (%rax,%r9), %xmm3
    sub     %r9, %rax
    movsd   (%rax), %xmm4
    add     %r9, %rax
    movsd   8(%rax), %xmm5
    movsd   -8(%rax), %xmm6

    movapd  %xmm0, %xmm7
    addsd   %xmm7, %xmm7            # twoCenter

    movapd  %xmm1, %xmm8
    addsd   %xmm2, %xmm8
    subsd   %xmm7, %xmm8            # Di

    movapd  %xmm3, %xmm9
    addsd   %xmm4, %xmm9
    subsd   %xmm7, %xmm9            # Dj

    movapd  %xmm5, %xmm10
    addsd   %xmm6, %xmm10
    subsd   %xmm7, %xmm10           # Dk

    movapd  %xmm8, %xmm11
    addsd   %xmm9, %xmm11
    addsd   %xmm10, %xmm11          # sum

    mulsd   %xmm15, %xmm11          # scaled

    movapd  %xmm0, %xmm12
    addsd   %xmm11, %xmm12          # result

    movsd   %xmm12, (%r12)

    add     $8, %rax
    add     $8, %r12
    sub     $1, %rbp
    jmp     .Lk_tail

.Lk_done:
    add     %r9, %rsi
    add     %r9, %rdi
    sub     $1, %r11
    jmp     .Lj_loop

.Lj_done:
    add     %r8, %rdx
    add     %r8, %rcx
    sub     $1, %r10
    jmp     .Li_loop

.Li_done:
    xchg    %r14, %r15              # swap SRC/DST roles for next sweep
    sub     $1, %r13
    jnz     .Lsweep

.Lend:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size heat3d, .-heat3d
