/* jacobi1d: 2*tsteps half-steps of 3-point Jacobi stencil */
/* void jacobi1d(long tsteps, long n, double *A, double *B) */
/* System V: tsteps=%rdi, n=%rsi, A=%rdx, B=%rcx */

    .section .rodata
    .align 8
.Lthree:
    .long 0x40080000          # 3.0 as 64-bit integer bit pattern
    .long 0x00000000

    .text
    .globl jacobi1d
    .type jacobi1d, @function
jacobi1d:
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    # half-steps = 2 * tsteps
    shl $1, %rdi              # rdi = 2*tsteps

    # r8 = 1 + ((n - 2) & -4)  : end of vector interior (exclusive), for the index i
    # n-2 is count of interior elements (indices 1..n-2)
    mov %rsi, %r8
    sub $2, %r8
    and $-4, %r8              # (n-2) & -4
    add $1, %r8               # 1 + ((n-2)&-4)

    # r9 = n - 1 : scalar loop end (exclusive) for index i
    mov %rsi, %r9
    sub $1, %r9               # r9 = n - 1

    # ymm2 = broadcast 3.0
    vmovddup $%.Lthree, %ymm2

    # main half-step loop
.Lhalf:
    test %rdi, %rdi
    jle .Ldone

    # vector part: i from 1 while i < r8, step 4
    mov $1, %rax              # i
.Lvec:
    cmp %r8, %rax
    jae .Lscal

    # base = rdx + 8*i - 8  (src[i-1..i+2])
    # src[i-1..i+2] at rdx + 8*i - 8
    lea -8(%rdx,%rax,8), %r10
    vmovupd (%r10), %ymm0        # src[i-1..i+2]
    vmovupd 8(%r10), %ymm1       # src[i..i+3]
    vmovupd 16(%r10), %ymm3      # src[i+1..i+4]

    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm3, %ymm0, %ymm0
    vdivpd %ymm2, %ymm0, %ymm0

    # store to dst + 8*i
    movq %rax, %r11
    vmovupd 0(%rcx,%r11,8), %ymm0

    add $4, %rax
    jmp .Lvec

.Lscal:
    # scalar part: i while i < r9
    # rax holds current i (either 1 if vector didn't run, or r8 if it did)
.Lscl:
    cmp %r9, %rax
    jae .Lswp

    # dst[i] = (src[i-1] + src[i] + src[i+1]) / 3.0
    # src + 8*(i-1)
    lea -8(%rdx,%rax,8), %r10
    vmovsd 0(%r10), %xmm0       # src[i-1]
    vmovsd 8(%r10), %xmm1       # src[i]
    vmovsd 16(%r10), %xmm3      # src[i+1]

    vaddsd %xmm1, %xmm0, %xmm0
    vaddsd %xmm3, %xmm0, %xmm0
    vdivsd %xmm2, %xmm0, %xmm0  # hmm ymm2 lower xmm is 3.0, ok

    movq %rax, %r11
    vmovsd 0(%rcx,%r11,8), %xmm0

    add $1, %rax
    jmp .Lscl

.Lswp:
    # swap source and destination
    xchg %rdx, %rcx
    dec %rdi
    jmp .Lhalf

.Ldone:
    vzeroupper
    ret

    .size jacobi1d, .-jacobi1d
