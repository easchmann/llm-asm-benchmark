    .text
    .globl  jacobi2d
    .type   jacobi2d, @function
# void jacobi2d(long tsteps /*rdi*/, long n /*rsi*/, double *A /*rdx*/, double *B /*rcx*/)
#
# One timestep = pass 1 (A -> B) + pass 2 (B -> A).  We run a loop of
# 2*tsteps passes, swapping the src/dst register roles after each pass.
#
# Register use inside the loops:
#   rax  = remaining pass count (2*tsteps)
#   r14  = s = 8*n, row stride in bytes
#   rdx  = n-1   (row loop bound i < n-1, tail bound j < n-1)
#   rcx  = n-5   (signed vector bound: full interior vector iff j <= n-5)
#   r12  = src base for current pass
#   r13  = dst base for current pass
#   r15  = i (row index, 1 .. n-2)
#   rbx  = up row pointer   = src + (i-1)*s
#   rbp  = mid row pointer  = src + i*s
#   r8   = down row pointer = src + (i+1)*s
#   r9   = dst row pointer  = dst + i*s
#   r10  = j (column index, element units)
#   ymm15 = 0.2 broadcast to all lanes (set up once, never clobbered)
jacobi2d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdx, %r12              # src = A
    movq    %rcx, %r13              # dst = B
    movq    %rsi, %r14
    shlq    $3, %r14                # s = 8*n (row stride in bytes)
    leaq    -1(%rsi), %rdx          # rdx = n-1
    leaq    -5(%rsi), %rcx          # rcx = n-5 (signed vector bound)
    leaq    (%rdi,%rdi), %rax       # rax = 2*tsteps
    vbroadcastsd .LC0(%rip), %ymm15 # 0.2 in all four lanes

    testq   %rax, %rax
    jz      .Ldone                  # tsteps == 0: nothing to do

.Lpass:                             # ---- one full-array pass ----
    # Row pointers for row i = 1:
    movq    %r12, %rbx              # up   = src + 0*s
    leaq    (%r12,%r14), %rbp       # mid  = src + 1*s
    leaq    (%r12,%r14,2), %r8      # down = src + 2*s
    leaq    (%r13,%r14), %r9        # drow = dst + 1*s
    movq    $1, %r15                # i = 1
.Lrowtest:
    cmpq    %rdx, %r15
    jge     .Lpassend               # loop while i < n-1  (i <= n-2)
    movq    $1, %r10                # j = 1
.Lvectest:
    cmpq    %rcx, %r10
    jg      .Ltailtest              # vector loop while j <= n-5 (signed)
    vmovupd 0(%rbp,%r10,8), %ymm0   # center: src[i][j..j+3]
    vmovupd -8(%rbp,%r10,8), %ymm1  # left:   src[i][j-1..j+2]
    vmovupd 8(%rbp,%r10,8), %ymm2   # right:  src[i][j+1..j+4]
    vmovupd 0(%rbx,%r10,8), %ymm3   # up:     src[i-1][j..j+3]
    vmovupd 0(%r8,%r10,8), %ymm4    # down:   src[i+1][j..j+3]
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0    # 0.2 * sum
    vmovupd %ymm0, 0(%r9,%r10,8)    # dst[i][j..j+3]
    addq    $4, %r10
    jmp     .Lvectest
.Ltailtest:
    cmpq    %rdx, %r10
    jge     .Lrownext               # scalar tail while j < n-1 (j <= n-2)
    vmovsd  0(%rbp,%r10,8), %xmm0   # center
    vmovsd  -8(%rbp,%r10,8), %xmm1  # left
    vmovsd  8(%rbp,%r10,8), %xmm2   # right
    vmovsd  0(%rbx,%r10,8), %xmm3   # up
    vmovsd  0(%r8,%r10,8), %xmm4    # down
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vaddsd  %xmm3, %xmm0, %xmm0
    vaddsd  %xmm4, %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0    # 0.2 * sum
    vmovsd  %xmm0, 0(%r9,%r10,8)
    addq    $1, %r10
    jmp     .Ltailtest
.Lrownext:
    addq    %r14, %rbx              # advance all four row pointers by s
    addq    %r14, %rbp
    addq    %r14, %r8
    addq    %r14, %r9
    incq    %r15
    jmp     .Lrowtest
.Lpassend:
    xchgq   %r12, %r13              # swap src/dst for the next pass
    decq    %rax
    jnz     .Lpass

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size   jacobi2d, .-jacobi2d

    .section .rodata
    .align 8
.LC0:
    .double 0.2

    .section .note.GNU-stack,"",@progbits
