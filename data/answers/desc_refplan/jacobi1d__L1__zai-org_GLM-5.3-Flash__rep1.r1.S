# void jacobi1d(long tsteps, long n, double *A, double *B)
# GNU assembler, AT&T syntax, System V x86-64 Linux
#
# Each half-step computes dst[i] = (src[i-1] + src[i] + src[i+1]) / 3.0
# for 1 <= i <= n-2, where src is %rdx and dst is %rcx. The two pointers
# are swapped after each half-step, so the first half-step goes A -> B and
# the second B -> A; after 2*tsteps half-steps both arrays have been
# updated tsteps times and the pointers are back in their original order
# (%rdx = A, %rcx = B).

    .text
    .globl  jacobi1d
    .p2align 4
jacobi1d:
    # %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B
    add     %rdi, %rdi              # %rdi = 2 * tsteps half-steps
    lea     -1(%rsi), %r9           # %r9 = n - 1 (exclusive end of interior)
    lea     -2(%rsi), %r8           # %r8 = n - 2
    and     $-4, %r8                # clear low two bits
    lea     1(%r8), %r8             # %r8 = 1 + ((n-2) & ~3)
    vbroadcastsd .LC0(%rip), %ymm2  # %ymm2 = {3.0, 3.0, 3.0, 3.0}

    .p2align 4
.Lhalf_step:
    # ---------- vector part: i = 1, 5, 9, ... while i < %r8 ----------
    mov     $1, %rax                # %rax = i
    cmp     %r8, %rax
    jae     .Lscalar_part
.Lvector_loop:
    vmovupd -8(%rdx,%rax,8), %ymm0  # src[i-1..i+2]
    vmovupd (%rdx,%rax,8), %ymm1    # src[i..i+3]
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd 8(%rdx,%rax,8), %ymm1   # src[i+1..i+4]
    vaddpd  %ymm1, %ymm0, %ymm0
    vdivpd  %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx,%rax,8)    # dst[i..i+3]
    add     $4, %rax
    cmp     %r8, %rax
    jb      .Lvector_loop

.Lscalar_part:
    # ---------- scalar part: i = %r8 ... n-2 ----------
    mov     %r8, %rax
    cmp     %r9, %rax
    jae     .Ldone_half
.Lscalar_loop:
    movsd   -8(%rdx,%rax,8), %xmm0  # src[i-1]
    movsd   (%rdx,%rax,8), %xmm1    # src[i]
    addsd   %xmm1, %xmm0
    movsd   8(%rdx,%rax,8), %xmm1   # src[i+1]
    addsd   %xmm1, %xmm0
    divsd   %xmm2, %xmm0            # / 3.0
    movsd   %xmm0, (%rcx,%rax,8)    # dst[i]
    add     $1, %rax
    cmp     %r9, %rax
    jb      .Lscalar_loop

.Ldone_half:
    xchg    %rdx, %rcx              # swap source and destination
    dec     %rdi
    jne     .Lhalf_step

    vzeroupper
    ret

    .section .rodata
    .align 8
.LC0:
    .double 3.0
