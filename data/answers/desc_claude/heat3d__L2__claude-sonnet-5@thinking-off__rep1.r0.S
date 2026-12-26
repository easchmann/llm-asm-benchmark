/*
 * void heat3d(long tsteps, long n, double *A, double *B)
 *
 * GNU as, AT&T syntax, x86-64 SysV ABI.
 * Uses AVX2 for the inner (k) loop (4 doubles/iteration), with a scalar
 * remainder loop for the tail. Two full passes per time step: A->B, B->A.
 */
    .text
    .globl heat3d
    .type heat3d,@function

heat3d:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    cmpq    $1, %rdi
    jl      .Lheat3d_ret
    cmpq    $3, %rsi
    jl      .Lheat3d_ret

    movq    %rdi, %r15      // tsteps
    movq    %rsi, %r14      // n
    movq    %rdx, %r12      // A
    movq    %rcx, %r13      // B

    xorq    %rbx, %rbx      // step counter
.Lheat3d_step_loop:
    cmpq    %r15, %rbx
    jge     .Lheat3d_ret

    movq    %r12, %rdi      // src = A
    movq    %r13, %rsi      // dst = B
    movq    %r14, %rdx      // n
    call    heat3d_pass

    movq    %r13, %rdi      // src = B
    movq    %r12, %rsi      // dst = A
    movq    %r14, %rdx      // n
    call    heat3d_pass

    incq    %rbx
    jmp     .Lheat3d_step_loop

.Lheat3d_ret:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size heat3d, . - heat3d

/*
 * heat3d_pass(src, dst, n): one update pass over interior points.
 *   rdi = src, rsi = dst, rdx = n
 *
 * dst[i,j,k] = src[i,j,k] + 0.125 * ( (src[i+1,j,k]-2*src[i,j,k]+src[i-1,j,k])
 *                                    +(src[i,j+1,k]-2*src[i,j,k]+src[i,j-1,k])
 *                                    +(src[i,j,k+1]-2*src[i,j,k]+src[i,j,k-1]) )
 * for 1<=i,j,k<=n-2.
 */
    .type heat3d_pass,@function
heat3d_pass:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    movq    %rdi, %r8        // src base
    movq    %rsi, %r9        // dst base
    movq    %rdx, %r10       // n

    movq    %r10, %r11
    imulq   %r10, %r11       // r11 = n*n  (plane stride, in elements)

    movq    %r10, %rbx
    subq    $2, %rbx         // rbx = n-2 = max valid index for i, j, k

    vbroadcastsd .Lc0125(%rip), %ymm14   // 0.125 in all 4 lanes (vector path)
    vmovsd       .Lc0125(%rip), %xmm15   // 0.125 scalar (remainder path)

    movq    $1, %rbp         // i = 1
.Lpass_i_loop:
    cmpq    %rbx, %rbp
    jg      .Lpass_i_done

    movq    $1, %r12         // j = 1
.Lpass_j_loop:
    cmpq    %rbx, %r12
    jg      .Lpass_j_done

    // offset (in elements) of (i, j, 0)
    movq    %rbp, %rax
    imulq   %r10, %rax       // i*n
    addq    %r12, %rax       // i*n + j
    imulq   %r10, %rax       // (i*n+j)*n

    leaq    (%r8,%rax,8), %r13      // &src[i,j,0]       (center row)

    movq    %rax, %rcx
    subq    %r11, %rcx
    leaq    (%r8,%rcx,8), %r14      // &src[i-1,j,0]

    movq    %rax, %rcx
    addq    %r11, %rcx
    leaq    (%r8,%rcx,8), %r15      // &src[i+1,j,0]

    movq    %rax, %rcx
    subq    %r10, %rcx
    leaq    (%r8,%rcx,8), %rdx      // &src[i,j-1,0]

    movq    %rax, %rcx
    addq    %r10, %rcx
    leaq    (%r8,%rcx,8), %rdi      // &src[i,j+1,0]

    leaq    (%r9,%rax,8), %rsi      // &dst[i,j,0]       (dst row base)

    movq    $1, %rcx                // k = 1

.Lpass_k_vec:
    // need k, k+1, k+2, k+3 all <= kmax  => k <= kmax - 3
    movq    %rbx, %rax
    subq    $3, %rax
    cmpq    %rax, %rcx
    jg      .Lpass_k_scalar

    vmovupd   (%r13,%rcx,8), %ymm0          // center: src[i,j,k..k+3]
    vmovupd   -8(%r13,%rcx,8), %ymm1        // left:   src[i,j,k-1..k+2]
    vmovupd   8(%r13,%rcx,8), %ymm2         // right:  src[i,j,k+1..k+4]

    vaddpd    %ymm1, %ymm2, %ymm3
    vaddpd    %ymm0, %ymm0, %ymm4           // 2*center
    vsubpd    %ymm4, %ymm3, %ymm3           // D_k

    vmovupd   (%r14,%rcx,8), %ymm5          // src[i-1,j,k..k+3]
    vmovupd   (%r15,%rcx,8), %ymm6          // src[i+1,j,k..k+3]
    vaddpd    %ymm5, %ymm6, %ymm7
    vsubpd    %ymm4, %ymm7, %ymm7           // D_i

    vmovupd   (%rdx,%rcx,8), %ymm8          // src[i,j-1,k..k+3]
    vmovupd   (%rdi,%rcx,8), %ymm9          // src[i,j+1,k..k+3]
    vaddpd    %ymm8, %ymm9, %ymm10
    vsubpd    %ymm4, %ymm10, %ymm10         // D_j

    vaddpd    %ymm3, %ymm7, %ymm11
    vaddpd    %ymm10, %ymm11, %ymm11        // D_i + D_j + D_k
    vmulpd    %ymm14, %ymm11, %ymm11        // *0.125
    vaddpd    %ymm0, %ymm11, %ymm11         // + center

    vmovupd   %ymm11, (%rsi,%rcx,8)

    addq    $4, %rcx
    jmp     .Lpass_k_vec

.Lpass_k_scalar:
    cmpq    %rbx, %rcx
    jg      .Lpass_k_done

    vmovsd    (%r13,%rcx,8), %xmm0
    vmovsd    -8(%r13,%rcx,8), %xmm1
    vmovsd    8(%r13,%rcx,8), %xmm2
    vaddsd    %xmm1, %xmm2, %xmm3
    vaddsd    %xmm0, %xmm0, %xmm4
    vsubsd    %xmm4, %xmm3, %xmm3           // D_k

    vmovsd    (%r14,%rcx,8), %xmm5
    vmovsd    (%r15,%rcx,8), %xmm6
    vaddsd    %xmm5, %xmm6, %xmm7
    vsubsd    %xmm4, %xmm7, %xmm7           // D_i

    vmovsd    (%rdx,%rcx,8), %xmm8
    vmovsd    (%rdi,%rcx,8), %xmm9
    vaddsd    %xmm8, %xmm9, %xmm10
    vsubsd    %xmm4, %xmm10, %xmm10         // D_j

    vaddsd    %xmm3, %xmm7, %xmm11
    vaddsd    %xmm10, %xmm11, %xmm11
    vmulsd    %xmm15, %xmm11, %xmm11        // *0.125
    vaddsd    %xmm0, %xmm11, %xmm11

    vmovsd    %xmm11, (%rsi,%rcx,8)

    incq    %rcx
    jmp     .Lpass_k_scalar

.Lpass_k_done:
    incq    %r12
    jmp     .Lpass_j_loop

.Lpass_j_done:
    incq    %rbp
    jmp     .Lpass_i_loop

.Lpass_i_done:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size heat3d_pass, . - heat3d_pass

    .section .rodata
    .align 32
.Lc0125:
    .double 0.125
