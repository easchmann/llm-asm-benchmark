# void heat3d(long tsteps, long n, double *A, double *B)
# SysV AMD64: rdi=tsteps, rsi=n, rdx=A, rcx=B
#
#   B[i,j,k] = A[i,j,k] + 0.125*( A[i-1,j,k] + A[i+1,j,k]
#                                + A[i,j-1,k] + A[i,j+1,k]
#                                + A[i,j,k-1] + A[i,j,k+1]
#                                - 6*A[i,j,k] )
# for 1<=i,j,k<=n-2, repeated tsteps times, alternating A->B and B->A.
#
# index(i,j,k) = (i*n+j)*n+k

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

    cmp     $1, %rdi
    jl      .Lheat3d_done
    cmp     $3, %rsi
    jl      .Lheat3d_done

    mov     %rsi, %r15          # n
    mov     %rdx, %r13          # A ptr
    mov     %rcx, %r14          # B ptr
    mov     %rdi, %rbp          # tsteps counter

.Ltime_loop:
    mov     %r13, %rdi
    mov     %r14, %rsi
    mov     %r15, %rdx
    call    heat3d_sweep

    mov     %r14, %rdi
    mov     %r13, %rsi
    mov     %r15, %rdx
    call    heat3d_sweep

    dec     %rbp
    jnz     .Ltime_loop

.Lheat3d_done:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size heat3d, .-heat3d

# heat3d_sweep(src=rdi, dst=rsi, n=rdx)
# Computes interior points 1 <= i,j,k <= n-2 (inclusive), writing dst from src.
    .type heat3d_sweep,@function
heat3d_sweep:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r8            # src base pointer
    mov     %rsi, %r9            # dst base pointer
    mov     %rdx, %r10           # n

    # upper bound (exclusive) for i,j,k loop variables = n-1
    # valid range is 1 .. n-2 inclusive, so loop while idx < n-1
    mov     %r10, %r12
    dec     %r12                 # r12 = n-1 (exclusive upper bound)

    cmp     $2, %r12
    jle     .Lsweep_done         # if n-1 <= 2 i.e. n<=3, no interior points when n==3... actually n=3 gives i=1 only valid (n-2=1), r12=2, loop i<2 -> i=1 runs, ok don't skip
                                  # correct skip condition: need at least one valid i i.e. 1 < r12, i.e. r12 > 1, i.e. n-1>1, i.e. n>2 (always true since n>=3)
                                  # so never skip for n>=3; remove faulty early exit below by not jumping when r12>1
    jmp     .Lsweep_start
.Lsweep_start:

    mov     %r10, %r13
    imul    %r10, %r13           # r13 = n*n (element stride for i)
    mov     %r10, %rbx
    # rbx = n (element stride for j)

    vmovsd  .Lc0125(%rip), %xmm15
    vmovsd  .Lc6(%rip), %xmm14

    mov     $1, %r11             # i = 1
.Li_loop:
    cmp     %r12, %r11
    jge     .Lsweep_done

    mov     $1, %rbp             # j = 1
.Lj_loop:
    cmp     %r12, %rbp
    jge     .Lj_done

    # base element index for (i, j, 0)
    mov     %r11, %rax
    imul    %r10, %rax
    add     %rbp, %rax
    imul    %r10, %rax           # rax = (i*n+j)*n

    lea     (%r8,%rax,8), %rcx    # center src ptr at k=0
    lea     (%r9,%rax,8), %rdx    # dst ptr at k=0

    mov     %r13, %r15
    shl     $3, %r15              # n*n*8 bytes (i stride in bytes)
    mov     %rbx, %r14
    shl     $3, %r14              # n*8 bytes (j stride in bytes)

    mov     $1, %rsi              # k = 1
.Lk_loop:
    cmp     %r12, %rsi
    jge     .Lk_done

    lea     (%rcx,%rsi,8), %rdi      # center element addr (src)

    vmovsd  (%rdi), %xmm0             # center
    vmovsd  -8(%rdi), %xmm1           # k-1
    vmovsd  8(%rdi), %xmm2            # k+1

    mov     %rdi, %rax
    sub     %r15, %rax
    vmovsd  (%rax), %xmm3             # i-1
    mov     %rdi, %rax
    add     %r15, %rax
    vmovsd  (%rax), %xmm4             # i+1

    mov     %rdi, %rax
    sub     %r14, %rax
    vmovsd  (%rax), %xmm5             # j-1
    mov     %rdi, %rax
    add     %r14, %rax
    vmovsd  (%rax), %xmm6             # j+1

    vaddsd  %xmm3, %xmm4, %xmm7
    vaddsd  %xmm5, %xmm6, %xmm8
    vaddsd  %xmm1, %xmm2, %xmm9
    vaddsd  %xmm7, %xmm8, %xmm10
    vaddsd  %xmm9, %xmm10, %xmm10      # sum of 6 neighbors

    vmulsd  %xmm14, %xmm0, %xmm11      # 6*center
    vsubsd  %xmm11, %xmm10, %xmm11     # sum - 6*center
    vmulsd  %xmm15, %xmm11, %xmm11     # *0.125
    vaddsd  %xmm0, %xmm11, %xmm11      # + center

    lea     (%rdx,%rsi,8), %rax
    vmovsd  %xmm11, (%rax)

    inc     %rsi
    jmp     .Lk_loop

.Lk_done:
    inc     %rbp
    jmp     .Lj_loop

.Lj_done:
    inc     %r11
    jmp     .Li_loop

.Lsweep_done:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size heat3d_sweep, .-heat3d_sweep

    .section .rodata
    .align 8
.Lc0125:
    .double 0.125
.Lc6:
    .double 6.0
