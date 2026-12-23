    .section .rodata
    .align 8
.Lthree:
    .double 3.0

    .text
    .globl jacobi1d
    .type jacobi1d, @function
jacobi1d:
    # System V: tsteps=%rdi, n=%rsi, A=%rdx, B=%rcx
    shl $1, %rdi              # half-steps = 2 * tsteps

    # r8 = end of vector part (exclusive): 1 + ((n-2) & -4)
    mov %rsi, %r8
    sub $2, %r8
    and $-4, %r8
    add $1, %r8

    # r9 = n - 1 (scalar loop bound, exclusive)
    mov %rsi, %r9
    sub $1, %r9

    # Broadcast 3.0 to ymm2
    vmovsd $.Lthree, %xmm2
    vinsertf128 $0, %xmm2, %ymm2, %ymm2

.Lhalf:
    test %rdi, %rdi
    jle .Ldone

    # Vector part: i from 1 to r8-1, step 4
    mov $1, %rax
.Lvec:
    cmp %r8, %rax
    jae .Lscal

    # src base for this block: src + 8*(i-1)
    lea -8(%rdx,%rax,8), %r10
    vmovupd (%r10), %ymm0         # src[i-1 .. i+2]
    vmovupd 8(%r10), %ymm1        # src[i   .. i+3]
    vmovupd 16(%r10), %ymm3       # src[i+1 .. i+4]

    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm3, %ymm0, %ymm0
    vdivpd %ymm2, %ymm0, %ymm0

    vmovupd 0(%rcx,%rax,8), %ymm0

    add $4, %rax
    jmp .Lvec

.Lscal:
    # Scalar part: i from rax to r9-1
.Lscl:
    cmp %r9, %rax
    jae .Lswp

    lea -8(%rdx,%rax,8), %r10
    movsd 0(%r10), %xmm0          # src[i-1]
    movsd 8(%r10), %xmm1          # src[i]
    movsd 16(%r10), %xmm3         # src[i+1]

    vaddsd %xmm1, %xmm0, %xmm0
    vaddsd %xmm3, %xmm0, %xmm0
    vdivsd $.Lthree, %xmm0, %xmm0

    movsd 0(%rcx,%rax,8), %xmm0

    add $1, %rax
    jmp .Lscl

.Lswp:
    xchg %rdx, %rcx
    dec %rdi
    jmp .Lhalf

.Ldone:
    vzeroupper
    ret

    .size jacobi1d, .-jacobi1d
