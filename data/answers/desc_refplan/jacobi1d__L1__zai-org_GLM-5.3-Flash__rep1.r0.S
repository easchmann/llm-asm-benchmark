# void jacobi1d(long tsteps, long n, double *A, double *B)
# GNU assembler, AT&T syntax, System V x86-64 Linux
#
# Each half-step: dst[i] = (src[i-1] + src[i] + src[i+1]) / 3.0 for 1 <= i <= n-2,
# where src is rdx and dst is rcx. The two pointers are swapped after each
# half-step, so the first half-step goes A -> B and the second B -> A; after
# 2*tsteps half-steps both arrays have been updated tsteps times and the
# pointers are back in their original order (rdx = A, rcx = B).

    .text
    .globl  jacobi1d
    .p2align 4
jacobi1d:
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    lea     rdi, [rdi + rdi]        # rdi = 2 * tsteps half-steps
    lea     r9,  [rsi - 1]          # r9 = n - 1 (exclusive end of interior)
    lea     r8,  [rsi - 2]          # r8 = n - 2
    and     r8,  -4                 # clear low two bits
    lea     r8,  [r8 + 1]           # r8 = 1 + ((n-2) & ~3), a multiple of 4 + 1
    vbroadcastsd ymm2, [rip + .LC0] # ymm2 = {3.0, 3.0, 3.0, 3.0}

    .p2align 4
.Lhalf_step:
    # ---------- vector part: i = 1, 5, 9, ... while i < r8 ----------
    mov     rax, 1                  # rax = i
    cmp     rax, r8
    jae     .Lscalar_part
.Lvector_loop:
    vmovupd ymm0, [rdx + rax*8 - 8] # src[i-1..i+2]
    vmovupd ymm1, [rdx + rax*8]     # src[i..i+3]
    vaddpd  ymm0, ymm0, ymm1
    vmovupd ymm1, [rdx + rax*8 + 8] # src[i+1..i+4]
    vaddpd  ymm0, ymm0, ymm1
    vdivpd  ymm0, ymm0, ymm2
    vmovupd [rcx + rax*8], ymm0     # dst[i..i+3]
    add     rax, 4
    cmp     rax, r8
    jb      .Lvector_loop

.Lscalar_part:
    # ---------- scalar part: i = r8 ... n-2 ----------
    mov     rax, r8                 # rax = i
    cmp     rax, r9
    jae     .Ldone_half
.Lscalar_loop:
    movsd   xmm0, [rdx + rax*8 - 8] # src[i-1]
    movsd   xmm1, [rdx + rax*8]     # src[i]
    addsd   xmm0, xmm1
    movsd   xmm1, [rdx + rax*8 + 8] # src[i+1]
    addsd   xmm0, xmm1
    divsd   xmm0, xmm2              # / 3.0
    movsd   [rcx + rax*8], xmm0     # dst[i]
    add     rax, 1
    cmp     rax, r9
    jb      .Lscalar_loop

.Ldone_half:
    xchg    rdx, rcx                # swap source and destination
    dec     rdi
    jne     .Lhalf_step

    vzeroupper
    ret

    .section .rodata
    .align 8
.LC0:
    .double 3.0
