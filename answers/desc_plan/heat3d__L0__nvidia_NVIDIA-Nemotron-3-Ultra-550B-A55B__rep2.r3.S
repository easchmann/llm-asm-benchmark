.section .rodata
.align 32
c_0_125:
    .double 0.125
c_m2_0:
    .double -2.0

.section .text
.globl heat3d
.align 16

.macro PASS src_base dest_base
    mov \dest_base, %r11
    sub \src_base, %r11          # r11 = dest - src (diff)

    mov %r13, %r8
    sub $2, %r8                  # r8 = n-2 (limit for i and j)

    mov $1, %rbp                 # i = 1
.i_loop\@:
    cmp %r8, %rbp
    jg .i_loop_end\@

    mov $1, %r9                  # j = 1
.j_loop\@:
    cmp %r8, %r9
    jg .j_loop_end\@

    # base_src = src_base + i*rbx + j*n*8
    mov %rbp, %rax
    imul %rbx, %rax              # i * n^2 * 8
    mov %r9, %rcx
    imul %r13, %rcx              # j * n
    shl $3, %rcx                 # j * n * 8
    add %rcx, %rax
    add \src_base, %rax          # rax = base_src

    # Compute n*8 in r10 (temporary)
    mov %r13, %r10
    shl $3, %r10                 # r10 = n*8

    # Neighbor plane base pointers
    mov %rax, %rcx
    sub %rbx, %rcx               # rcx = base_src_im1
    mov %rax, %rdx
    add %rbx, %rdx               # rdx = base_src_ip1
    mov %rax, %rsi
    add %r10, %rsi               # rsi = base_src_jp1
    mov %rax, %rdi
    sub %r10, %rdi               # rdi = base_src_jm1

    # k loop
    push %r9                     # save j
    push %r8                     # save scalar limit (n-2)
    lea (%rax, %r11), %r9        # r9 = base_dest
    sub $3, %r8                  # r8 = vector limit (n-5)
    mov $1, %r10                 # k = 1
    cmp %r10, %r8
    jl .vector_end\@             # if k > vector_limit, skip vector loop

.vector_loop\@:
    # Load center plane vectors (src)
    vmovupd (%rax,%r10,8), %ymm0           # center: k, k+1, k+2, k+3
    vmovupd 8(%rax,%r10,8), %ymm1          # kp1:   k+1, k+2, k+3, k+4
    vmovupd -8(%rax,%r10,8), %ymm2         # km1:   k-1, k, k+1, k+2

    # Load neighbor planes (only center needed)
    vmovupd (%rdx,%r10,8), %ymm3           # ip1 center
    vmovupd (%rcx,%r10,8), %ymm4           # im1 center
    vmovupd (%rsi,%r10,8), %ymm5           # jp1 center
    vmovupd (%rdi,%r10,8), %ymm6           # jm1 center

    # i-direction: 0.125 * (ip1 - 2*center + im1)
    vsubpd %ymm0, %ymm3, %ymm7
    vsubpd %ymm0, %ymm7, %ymm7
    vaddpd %ymm4, %ymm7, %ymm7
    vmulpd %ymm14, %ymm7, %ymm7

    # j-direction: 0.125 * (jp1 - 2*center + jm1)
    vsubpd %ymm0, %ymm5, %ymm8
    vsubpd %ymm0, %ymm8, %ymm8
    vaddpd %ymm6, %ymm8, %ymm8
    vmulpd %ymm14, %ymm8, %ymm8

    # k-direction: 0.125 * (kp1 - 2*center + km1)
    vsubpd %ymm0, %ymm1, %ymm9
    vsubpd %ymm0, %ymm9, %ymm9
    vaddpd %ymm2, %ymm9, %ymm9
    vmulpd %ymm14, %ymm9, %ymm9

    # Sum: term_i + term_j + term_k + center
    vaddpd %ymm8, %ymm7, %ymm10
    vaddpd %ymm9, %ymm10, %ymm10
    vaddpd %ymm0, %ymm10, %ymm10

    # Store to dest (base_dest = r9)
    vmovupd %ymm10, (%r9,%r10,8)

    add $4, %r10
    cmp %r10, %r8
    jge .vector_loop\@

.vector_end\@:
    pop %r8                      # restore scalar limit (n-2)
    cmp %r10, %r8
    jl .scalar_end\@             # if k > limit, skip scalar loop

.scalar_loop\@:
    # Load scalars
    movsd (%rax,%r10,8), %xmm0           # center
    movsd 8(%rax,%r10,8), %xmm1          # kp1
    movsd -8(%rax,%r10,8), %xmm2         # km1
    movsd (%rdx,%r10,8), %xmm3           # ip1
    movsd (%rcx,%r10,8), %xmm4           # im1
    movsd (%rsi,%r10,8), %xmm5           # jp1
    movsd (%rdi,%r10,8), %xmm6           # jm1

    # i-dir
    movsd %xmm3, %xmm7
    subsd %xmm0, %xmm7
    subsd %xmm0, %xmm7
    addsd %xmm4, %xmm7
    mulsd %xmm14, %xmm7

    # j-dir
    movsd %xmm5, %xmm8
    subsd %xmm0, %xmm8
    subsd %xmm0, %xmm8
    addsd %xmm6, %xmm8
    mulsd %xmm14, %xmm8

    # k-dir
    movsd %xmm1, %xmm9
    subsd %xmm0, %xmm9
    subsd %xmm0, %xmm9
    addsd %xmm2, %xmm9
    mulsd %xmm14, %xmm9

    # sum
    addsd %xmm8, %xmm7
    addsd %xmm9, %xmm7
    addsd %xmm0, %xmm7

    # store
    movsd %xmm7, (%r9,%r10,8)

    inc %r10
    cmp %r10, %r8
    jle .scalar_loop\@

.scalar_end\@:
    pop %r9                      # restore j
.j_loop_end\@:
    inc %r9
    jmp .j_loop\@

.i_loop_end\@:
.endm

heat3d:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub $16, %rsp                # align stack to 32 bytes

    # Arguments: rdi=tsteps, rsi=n, rdx=A, rcx=B
    mov %rdi, %r12               # tsteps
    mov %rsi, %r13               # n
    mov %rdx, %r14               # A (fixed)
    mov %rcx, %r15               # B (fixed)

    # rbx = n * n * 8
    mov %r13, %rax
    imul %r13, %rax
    shl $3, %rax
    mov %rax, %rbx

    # Broadcast constants
    vbroadcastsd c_0_125(%rip), %ymm14
    vbroadcastsd c_m2_0(%rip), %ymm15
    movsd c_0_125(%rip), %xmm14
    movsd c_m2_0(%rip), %xmm15

.tstep_loop:
    # Pass 1: A -> B
    PASS %r14, %r15
    # Pass 2: B -> A
    PASS %r15, %r14

    dec %r12
    jnz .tstep_loop

    add $16, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
