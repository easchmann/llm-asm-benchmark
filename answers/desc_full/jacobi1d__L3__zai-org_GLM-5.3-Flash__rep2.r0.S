# jacobi1d(long tsteps, long n, double *A, double *B)
#
# Per timestep:
#   B[i] = (A[i-1] + A[i] + A[i+1]) / 3   for i = 1 .. n-2
#   A[i] = (B[i-1] + B[i] + B[i+1]) / 3   for i = 1 .. n-2
# Boundary elements A[0], A[n-1], B[0], B[n-1] are never written.
#
# System V AMD64 arguments:
#   rdi = tsteps   rsi = n   rdx = A   rcx = B
#
# Uses AVX (256-bit) for the main body, scalar AVX for the tail.
# The pass is executed twice per timestep with the src/dst pointers
# swapped between the passes (A->B, then B->A).

    .text
    .globl  jacobi1d
    .type   jacobi1d, @function
    .balign 16
jacobi1d:
    push    %r12                        # r12 is callee-saved; save it
    mov     $2, %r12d                   # two passes per timestep remaining
    test    %rdi, %rdi                  # (defensive) tsteps == 0 -> done
    jz      .Ldone

.Lpass:                                 # ---- pass setup ----
    mov     %rsi, %r8
    sub     $2, %r8                     # r8 = n-2  (count AND last interior index;
                                        #      interiors are indices 1 .. n-2)
    mov     %r8, %r9
    and     $3, %r9                     # r9 = number of tail elements (scalar)
    mov     %r8, %r10
    sub     %r9, %r10                   # r10 = elements covered by vector loop
    xor     %r11d, %r11d                # r11 = j, block start element offset
    cmp     %r10, %r11
    jae     .Lscalar

.Lvec:                                  # ---- vectorized body: 4 outputs/iter
    lea     (%rdx,%r11,8), %rax         # rax = &src[j]  (src[i-1] for first out)
    vmovupd (%rax), %ymm0               # src[i-1 .. i+2]
    vmovupd 8(%rax), %ymm1              # src[i   .. i+3]
    vmovupd 16(%rax), %ymm2             # src[i+1 .. i+4]
    vaddpd  %ymm0, %ymm0, %ymm0         # src[i-1..] + src[i..]
    vaddpd  %ymm2, %ymm0, %ymm0         # + src[i+1..]
    vmulpd  .Lthird(%rip), %ymm0, %ymm0 # * (1/3)
    vmovupd %ymm0, 8(%rcx,%r11,8)       # dst[i .. i+3]
    add     $4, %r11
    cmp     %r10, %r11
    jb      .Lvec

.Lscalar:                               # ---- scalar tail (0..3 elements)
    lea     1(%r10), %rax               # rax = i, one past the vectorized part
.Lsl:
    inc     %rax
    cmp     %r8, %rax
    ja      .Lpass_end                  # i > n-2 -> interior exhausted
    vmovsd  -8(%rdx,%rax,8), %xmm0      # src[i-1]
    vaddsd  (%rdx,%rax,8), %xmm0, %xmm0 # + src[i]
    vaddsd  8(%rdx,%rax,8), %xmm0, %xmm0# + src[i+1]
    vmulsd  .Lthird(%rip), %xmm0, %xmm0 # * (1/3)
    vmovsd  %xmm0, (%rcx,%rax,8)        # dst[i]
    jmp     .Lsl

.Lpass_end:
    xchg    %rdx, %rcx                  # swap src <-> dst for the next pass;
                                        # after the 2nd pass this also restores
                                        # rdx=A, rcx=B for the next timestep
    dec     %r12d
    jnz     .Lpass                      # second pass of this timestep
    dec     %rdi
    jz      .Ldone                      # all timesteps finished
    mov     $2, %r12d
    jmp     .Lpass

.Ldone:
    pop     %r12
    ret

    .balign 32
.Lthird:                                # double 1.0/3.0, replicated for vmulpd
    .quad 0x3fd5555555555555
    .quad 0x3fd5555555555555
    .quad 0x3fd5555555555555
    .quad 0x3fd5555555555555

    .size jacobi1d, .-jacobi1d
