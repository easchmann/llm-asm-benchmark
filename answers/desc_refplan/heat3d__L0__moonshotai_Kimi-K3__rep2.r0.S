# heat3d: void heat3d(long tsteps /*rdi*/, long n /*rsi*/,
#                     double *A /*rdx*/, double *B /*rcx*/)
# x86-64 Linux, System V ABI, AVX. No external calls.
#
# Two half-steps per time step (A->B, then B->A): run 2*tsteps stencil
# sweeps, swapping the source (rdx) and destination (rcx) after each sweep.
#
# Registers:
#   rdi = n-1 (common upper bound for the i, j and scalar k loops)
#   rsi = n
#   rdx = source base, rcx = destination base (swapped every sweep)
#   r15 = 8*n*n (bytes per i-plane)
#   r11 = 1 + ((n-2) & -4), end of the vector part over k
#   r8 = i, r9 = j, r10 = k
#   rax = source line (i, j, 0);  r14 = destination line
#   rbx = line (i-1, j), rbp = line (i+1, j)
#   r12 = line (i, j-1), r13 = line (i, j+1)
#   ymm15 = 0.125 broadcast; ymm0-ymm4 temporaries
#   (%rsp) = remaining half-steps

    .text
    .globl  heat3d
    .type   heat3d, @function
heat3d:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    vbroadcastsd .LC0(%rip), %ymm15     # 0.125 in all four lanes

    addq    %rdi, %rdi                  # 2 * tsteps half-steps
    pushq   %rdi                        # half-step counter on the stack

    leaq    -1(%rsi), %rdi              # rdi = n - 1

    movq    %rsi, %r15
    imulq   %rsi, %r15
    shlq    $3, %r15                    # r15 = 8*n*n

    movq    %rsi, %r11
    subq    $2, %r11
    andq    $-4, %r11
    addq    $1, %r11                    # r11 = 1 + ((n-2) & -4)

.Lhalfstep:
    movq    $1, %r8                     # i = 1
.Liloop:
    movq    $1, %r9                     # j = 1
.Ljloop:
    # rax = src + 8 * ((i*n + j) * n)  ->  line (i, j, 0)
    movq    %r8, %rax
    imulq   %rsi, %rax
    addq    %r9, %rax
    imulq   %rsi, %rax
    leaq    (%rdx,%rax,8), %rax

    # r14 = destination line at the same offset
    movq    %rax, %r14
    subq    %rdx, %r14
    addq    %rcx, %r14

    # neighbour lines
    movq    %rsi, %r13
    shlq    $3, %r13                    # 8*n
    movq    %rax, %r12
    subq    %r13, %r12                  # r12 = line (i, j-1)
    addq    %rax, %r13                  # r13 = line (i, j+1)
    movq    %rax, %rbx
    subq    %r15, %rbx                  # rbx = line (i-1, j)
    movq    %rax, %rbp
    addq    %r15, %rbp                  # rbp = line (i+1, j)

    movq    $1, %r10                    # k = 1

    # ---- vector part: 4 elements per iteration while k < r11 ----
.Lkvec:
    cmpq    %r11, %r10
    jge     .Lkvec_done

    vmovupd (%rax,%r10,8), %ymm0        # c
    vaddpd  %ymm0, %ymm0, %ymm1         # 2*c

    vmovupd (%rbp,%r10,8), %ymm2        # (i+1,j,k)
    vsubpd  %ymm1, %ymm2, %ymm2
    vaddpd  (%rbx,%r10,8), %ymm2, %ymm2 # + (i-1,j,k)
    vmulpd  %ymm15, %ymm2, %ymm2        # 0.125 * d_i

    vmovupd (%r13,%r10,8), %ymm3        # (i,j+1,k)
    vsubpd  %ymm1, %ymm3, %ymm3
    vaddpd  (%r12,%r10,8), %ymm3, %ymm3 # + (i,j-1,k)
    vmulpd  %ymm15, %ymm3, %ymm3        # 0.125 * d_j

    vmovupd 8(%rax,%r10,8), %ymm4       # (i,j,k+1)
    vsubpd  %ymm1, %ymm4, %ymm4
    vaddpd  -8(%rax,%r10,8), %ymm4, %ymm4 # + (i,j,k-1)
    vmulpd  %ymm15, %ymm4, %ymm4        # 0.125 * d_k

    vaddpd  %ymm3, %ymm2, %ymm2         # t_i + t_j
    vaddpd  %ymm4, %ymm2, %ymm2         # + t_k
    vaddpd  %ymm0, %ymm2, %ymm2         # + c
    vmovupd %ymm2, (%r14,%r10,8)

    addq    $4, %r10
    jmp     .Lkvec
.Lkvec_done:

    # ---- scalar tail while k < n-1 ----
.Lkscal:
    cmpq    %rdi, %r10
    jge     .Lkscal_done

    vmovsd  (%rax,%r10,8), %xmm0
    vaddsd  %xmm0, %xmm0, %xmm1
    vmovsd  (%rbp,%r10,8), %xmm2
    vsubsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%rbx,%r10,8), %xmm2, %xmm2
    vmulsd  %xmm15, %xmm2, %xmm2
    vmovsd  (%r13,%r10,8), %xmm3
    vsubsd  %xmm1, %xmm3, %xmm3
    vaddsd  (%r12,%r10,8), %xmm3, %xmm3
    vmulsd  %xmm15, %xmm3, %xmm3
    vmovsd  8(%rax,%r10,8), %xmm4
    vsubsd  %xmm1, %xmm4, %xmm4
    vaddsd  -8(%rax,%r10,8), %xmm4, %xmm4
    vmulsd  %xmm15, %xmm4, %xmm4
    vaddsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm4, %xmm2, %xmm2
    vaddsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, (%r14,%r10,8)

    addq    $1, %r10
    jmp     .Lkscal
.Lkscal_done:

    addq    $1, %r9
    cmpq    %rdi, %r9                   # j < n-1 ?
    jl      .Ljloop

    addq    $1, %r8
    cmpq    %rdi, %r8                   # i < n-1 ?
    jl      .Liloop

    xchgq   %rdx, %rcx                  # swap source / destination

    decq    (%rsp)                      # one more half-step done
    jne     .Lhalfstep

    addq    $8, %rsp                    # drop the half-step counter
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    vzeroupper
    ret
    .size   heat3d, .-heat3d

    .section .rodata
    .align 8
.LC0:
    .double 0.125

    .section .note.GNU-stack,"",@progbits
