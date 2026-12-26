# jacobi1d: 1-D Jacobi stencil (3-point average), tsteps timesteps.
# void jacobi1d(long tsteps, long n, double *A, double *B)
# SysV AMD64: rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Strategy: a single generic sweep "dst[i] = (src[i-1]+src[i]+src[i+1])/3"
# executed 2*tsteps times, swapping src/dst roles after each sweep.
# Sweep 1 is A->B, sweep 2 is B->A, exactly matching the C semantics.
# Interior index range: i = 1 .. n-2 (boundaries 0 and n-1 never written).
# AVX (256-bit) main loop, scalar cleanup loop for the 0-3 tail elements.

    .text
    .globl  jacobi1d
    .type   jacobi1d, @function
jacobi1d:
    test    %rdi, %rdi
    jle     .Lret                   # guard: tsteps <= 0 -> nothing to do
    mov     %rdx, %r8               # r8  = src (starts at A)
    mov     %rcx, %r9               # r9  = dst (starts at B)
    lea     (%rdi,%rdi), %r10       # r10 = 2*tsteps (sweep countdown)
    lea     -1(%rsi), %r11          # r11 = n-1 (exclusive scalar bound)
    lea     -5(%rsi), %rdx          # rdx = n-5 (inclusive vector bound)
    vbroadcastsd .LCthird(%rip), %ymm0  # ymm0 = 1/3 in all four lanes

.Louter:
    mov     $1, %eax                # i = 1, first interior index

    # Vector loop: legal while i+3 <= n-2, i.e. i <= n-5 (signed compare)
.Lvec:
    cmp     %rdx, %rax
    jg      .Lscalar
    vmovupd -8(%r8,%rax,8), %ymm1   # src[i-1 .. i+2]
    vmovupd  (%r8,%rax,8), %ymm2    # src[i   .. i+3]
    vmovupd  8(%r8,%rax,8), %ymm3   # src[i+1 .. i+4]
    vaddpd  %ymm2, %ymm1, %ymm1     # (src[i-1]+src[i])  -- preserves C order
    vaddpd  %ymm3, %ymm1, %ymm1     #    +src[i+1]
    vmulpd  %ymm0, %ymm1, %ymm1     # * (1/3)
    vmovupd %ymm1, (%r9,%rax,8)     # dst[i .. i+3]
    add     $4, %rax
    jmp     .Lvec

    # Scalar tail: while i < n-1 (signed compare), one element at a time
.Lscalar:
    cmp     %r11, %rax
    jge     .Lsweep_done
    vmovsd  -8(%r8,%rax,8), %xmm1   # src[i-1]
    vaddsd   (%r8,%rax,8), %xmm1, %xmm1   # + src[i]
    vaddsd  8(%r8,%rax,8), %xmm1, %xmm1   # + src[i+1]
    vmulsd  %xmm0, %xmm1, %xmm1     # * (1/3)
    vmovsd  %xmm1, (%r9,%rax,8)     # dst[i]
    add     $1, %rax
    jmp     .Lscalar

.Lsweep_done:
    xchg    %r8, %r9                # swap roles: dst of this sweep is src of next
    dec     %r10
    jnz     .Louter
    vzeroupper
.Lret:
    ret
    .size   jacobi1d, .-jacobi1d

    .section .rodata
    .align 8
.LCthird:
    .quad   0x3FD5555555555555      # double nearest to 1/3

    .section .note.GNU-stack,"",@progbits
