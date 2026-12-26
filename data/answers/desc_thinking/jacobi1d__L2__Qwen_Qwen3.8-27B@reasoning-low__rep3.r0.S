.globl jacobi1d
.text

.section .rodata
.align 32
.Lone_third_ymm:
    .quad 0x3FD5555555555555
    .quad 0x3FD5555555555555
    .quad 0x3FD5555555555555
    .quad 0x3FD5555555555555
.Lone_third_sd:
    .quad 0x3FD5555555555555

.text

.type jacobi1d, @function
jacobi1d:
    push   rbx
    push   r12
    push   r13
    push   r14
    push   r15

    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    mov    r14, rdi            # r14 = tsteps
    mov    r15, rsi            # r15 = n
    mov    rbx, rdx            # rbx = A_base
    mov    r13, rcx            # r13 = B_base

    # vec_count = (n-2)/4, rem = (n-2)%4
    lea    r12, [rsi - 2]
    mov    rax, r12
    shr    rax, 2
    mov    r8, rax             # r8 = vec_count
    and    r12, 3              # r12 = rem

    vmovapd ymm0, .Lone_third_ymm

.Louter:
    # ===== Phase 1: B[i] = (A[i-1]+A[i]+A[i+1])/3 for i=1..n-2 =====
    lea    rax, 8(%rbx)        # &A[1]
    lea    r9,  16(%rbx)       # &A[2]
    lea    r10, 8(%r13)        # &B[1]
    mov    rdx, rbx            # &A[0]
    mov    rcx, r8
    test   rcx, rcx
    jz     .Lp1schk

.Lp1v:
        vmovupd ymm1, (%rdx)
        vmovupd ymm2, (%rax)
        vmovupd ymm3, (%r9)
        vaddpd  ymm1, ymm1, ymm2
        vaddpd  ymm1, ymm1, ymm3
        vmulpd  ymm1, ymm1, ymm0
        vmovupd ymm1, (%r10)
        add     $32, %rdx
        add     $32, %rax
        add     $32, %r9
        add     $32, %r10
        dec     rcx
        jnz     .Lp1v
.Lp1schk:
    mov    rcx, r12
    test   rcx, rcx
    jz     .Lp1done

.Lp1s:
        movsd   xmm1, (%rdx)
        addsd   xmm1, (%rax)
        addsd   xmm1, (%r9)
        mulsd   xmm1, .Lone_third_sd
        movsd   (%r10), xmm1
        add     $8, %rdx
        add     $8, %rax
        add     $8, %r9
        add     $8, %r10
        dec     rcx
        jnz     .Lp1s
.Lp1done:

    # ===== Phase 2: A[i] = (B[i-1]+B[i]+B[i+1])/3 for i=1..n-2 =====
    lea    rax, 8(%r13)        # &B[1]
    lea    r9,  16(%r13)       # &B[2]
    lea    r10, 8(%rbx)        # &A[1]
    mov    rdx, r13            # &B[0]
    mov    rcx, r8
    test   rcx, rcx
    jz     .Lp2schk

.Lp2v:
        vmovupd ymm1, (%rdx)
        vmovupd ymm2, (%rax)
        vmovupd ymm3, (%r9)
        vaddpd  ymm1, ymm1, ymm2
        vaddpd  ymm1, ymm1, ymm3
        vmulpd  ymm1, ymm1, ymm0
        vmovupd ymm1, (%r10)
        add     $32, %rdx
        add     $32, %rax
        add     $32, %r9
        add     $32, %r10
        dec     rcx
        jnz     .Lp2v
.Lp2schk:
    mov    rcx, r12
    test   rcx, rcx
    jz     .Lp2done

.Lp2s:
        movsd   xmm1, (%rdx)
        addsd   xmm1, (%rax)
        addsd   xmm1, (%r9)
        mulsd   xmm1, .Lone_third_sd
        movsd   (%r10), xmm1
        add     $8, %rdx
        add     $8, %rax
        add     $8, %r9
        add     $8, %r10
        dec     rcx
        jnz     .Lp2s
.Lp2done:

    dec    r14
    jnz    .Louter

    vzeroallp
    pop    r15
    pop    r14
    pop    r13
    pop    r12
    pop    rbx
    ret

.size jacobi1d, .-jacobi1d
