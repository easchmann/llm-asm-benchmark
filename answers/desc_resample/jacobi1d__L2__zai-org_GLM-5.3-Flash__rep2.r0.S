# jacobi1d: tsteps iterations of a 3-point Jacobi stencil.
# Each timestep:
#   B[i] = (A[i-1] + A[i] + A[i+1]) / 3   for 1 <= i <= n-2
#   A[i] = (B[i-1] + B[i] + B[i+1]) / 3   for 1 <= i <= n-2
# Boundaries A[0], A[n-1], B[0], B[n-1] are never written.

    .text
    .globl  jacobi1d
    .type   jacobi1d, @function
jacobi1d:
    # %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    lea     (%rdi,%rdi), %r13        # number of half-steps = 2*tsteps
    lea     -2(%rsi), %r14           # m = n-2 interior elements
    mov     %rdx, %r12               # src = A
    mov     %rcx, %rbx               # dst = B

    vbroadcastsd .Lc3(%rip), %ymm4   # ymm4 = broadcast 3.0 (low xmm lane also 3.0)

.Lhalf:
    # dst[i] = (src[i-1] + src[i] + src[i+1]) / 3 for i = 1 .. n-2
    mov     %rbx, %r15
    add     $8, %r15                 # dst pointer to element index 1 (byte 8)
    xor     %eax, %eax               # byte offset j*8 (j = 0 .. m-1)
    mov     %r14, %rcx               # remaining elements

.Lvloop:                             # 4 doubles per iteration (AVX2, ymm)
    cmp     $4, %rcx
    jl      .Ltail
    vmovupd (%r12,%rax),  %ymm0      # src[j .. j+3]     -> src[i-1]
    vmovupd 8(%r12,%rax), %ymm1      # src[j+1 .. j+4]   -> src[i]
    vmovupd 16(%r12,%rax),%ymm2      # src[j+2 .. j+5]   -> src[i+1]
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vdivpd  %ymm4, %ymm0, %ymm0
    vmovupd %ymm0, (%r15,%rax)       # dst[j+1 .. j+4]
    add     $32, %rax
    sub     $4, %rcx
    jmp     .Lvloop

.Ltail:                              # 2 doubles per iteration (xmm)
    cmp     $2, %rcx
    jl      .Llast
    vmovupd (%r12,%rax),  %xmm0
    vmovupd 8(%r12,%rax), %xmm1
    vmovupd 16(%r12,%rax),%xmm2
    vaddpd  %xmm1, %xmm0, %xmm0
    vaddpd  %xmm2, %xmm0, %xmm0
    vdivpd  %xmm4, %xmm0, %xmm0
    vmovupd %xmm0, (%r15,%rax)
    add     $16, %rax
    sub     $2, %rcx

.Llast:                              # final single element (scalar)
    test    %rcx, %rcx
    jz      .Lswap
    vmovsd  (%r12,%rax),  %xmm0
    vaddsd  8(%r12,%rax), %xmm0, %xmm0
    vaddsd  16(%r12,%rax),%xmm0, %xmm0
    vdivsd  %xmm4, %xmm0, %xmm0
    vmovsd  %xmm0, (%r15,%rax)

.Lswap:
    # swap src and dst for the second half-step (and for the next timestep)
    xchg    %r12, %rbx
    dec     %r13
    jnz     .Lhalf

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
.Lfunc_end:
    .size   jacobi1d, .Lfunc_end - jacobi1d

    .section .rodata
    .align  16
.Lc3:
    .double 3.0

    .section .note.GNU-stack,"",@progbits
