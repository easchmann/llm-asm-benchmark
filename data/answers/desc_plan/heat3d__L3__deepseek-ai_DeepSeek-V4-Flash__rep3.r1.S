    .text
    .globl  heat3d
    .type   heat3d, @function

heat3d:
    # Save callee-saved registers
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Check if n <= 2 (no interior points)
    cmp     $2, %rsi
    jle     .Ldone

    # rbx = n
    mov     %rsi, %rbx

    # r10 = n * 8 (row stride in bytes)
    lea     (%rsi,%rsi,4), %rax
    shl     $1, %rax        # This gives n*10, not n*8. Fix:
    # Actually compute n*8 directly:
    mov     %rsi, %r10
    shl     $3, %r10        # r10 = n * 8

    # r11 = n*n*8 (plane stride in bytes)
    mov     %rsi, %rax
    imul    %rsi, %rax      # rax = n*n
    shl     $3, %rax        # rax = n*n*8
    mov     %rax, %r11

    # Load 0.125 and 6.0 as immediate constants in SSE registers
    # We'll use scalar constants from .rodata
    movsd   .Lconst_0125(%rip), %xmm0
    vbroadcastsd %xmm0, %ymm8      # ymm8 = 0.125

    movsd   .Lconst_6(%rip), %xmm1
    vbroadcastsd %xmm1, %ymm9      # ymm9 = 6.0

    # r12 = A base, r13 = B base
    mov     %rdx, %r12
    mov     %rcx, %r13

    # r14 = tsteps counter
    mov     %rdi, %r14

.Ltstep_loop:
    # Phase 1: A -> B
    mov     %r12, %r15   # src base = A
    mov     %r13, %rbp   # dst base = B
    call    .Lheat_kernel

    # Phase 2: B -> A
    mov     %r13, %r15   # src base = B
    mov     %r12, %rbp   # dst base = A
    call    .Lheat_kernel

    dec     %r14
    jnz     .Ltstep_loop

    jmp     .Ldone

# ------------------------------------------------------------------
# Internal kernel: performs one full pass from source (r15) to dest (rbp)
# Handles all i, j, k interior points
# rbx = n, r10 = row_stride (n*8), r11 = plane_stride (n*n*8)
.Lheat_kernel:
    # i loop: from 1 to n-2
    mov     $1, %rax
.Li_loop:
    # if i >= n, done
    cmp     %rbx, %rax
    jge     .Lkernel_done

    # compute src_plane = r15 + i*r11
    mov     %rax, %rcx
    imul    %r11, %rcx
    add     %r15, %rcx          # src_plane

    # compute dst_plane = rbp + i*r11
    mov     %rax, %rdx
    imul    %r11, %rdx
    add     %rbp, %rdx          # dst_plane

    # j loop: from 1 to n-2
    mov     $1, %rsi
.Lj_loop:
    cmp     %rbx, %rsi
    jge     .Lnext_i

    # src_row = src_plane + j*r10
    mov     %rsi, %r8
    imul    %r10, %r8
    add     %rcx, %r8           # src_row

    # dst_row = dst_plane + j*r10
    mov     %rsi, %r9
    imul    %r10, %r9
    add     %rdx, %r9           # dst_row

    # k = 1
    mov     $1, %rdi

    # vectorized part: process 4 doubles at a time
    # number of full vectors = (n-2) / 4
    mov     %rbx, %rax
    sub     $2, %rax            # n-2
    shr     $2, %rax            # /4
    test    %rax, %rax
    jz      .Lscalar_start

    # save vector count in r13 (note: r13 is caller-saved? Actually we saved it, but we can use it here)
    mov     %rax, %r13

.Lvec_loop:
    # load center: src_row + k*8
    lea     (%r8,%rdi,8), %r14
    vmovupd (%r14), %ymm0        # center

    # left neighbor (k-1)
    vmovupd -8(%r14), %ymm1
    # right neighbor (k+1)
    vmovupd 8(%r14), %ymm2

    # previous j (row - row_stride)
    vmovupd -(%r10,%r14,1), %ymm3   # using (%r14,%r10) with negative? Use separate addressing
    # Actually: lea -%r10(%r14), %rax_tmp; but we can do:
    # We'll just compute address manually:
    mov     %r14, %rax
    sub     %r10, %rax
    vmovupd (%rax), %ymm3

    # next j (row + row_stride)
    mov     %r14, %rax
    add     %r10, %rax
    vmovupd (%rax), %ymm4

    # previous i (plane - plane_stride)
    mov     %r14, %rax
    sub     %r11, %rax
    vmovupd (%rax), %ymm5

    # next i (plane + plane_stride)
    mov     %r14, %rax
    add     %r11, %rax
    vmovupd (%rax), %ymm6

    # sum = center + left + right + prev_j + next_j + prev_i + next_i
    vaddpd  %ymm1, %ymm0, %ymm7     # center + left
    vaddpd  %ymm2, %ymm7, %ymm7     # + right
    vaddpd  %ymm3, %ymm7, %ymm7     # + prev_j
    vaddpd  %ymm4, %ymm7, %ymm7     # + next_j
    vaddpd  %ymm5, %ymm7, %ymm7     # + prev_i
    vaddpd  %ymm6, %ymm7, %ymm7     # + next_i

    # subtract 6*center
    vmulpd  %ymm9, %ymm0, %ymm0     # 6*center
    vsubpd  %ymm0, %ymm7, %ymm7     # sum - 6*center

    # multiply by 0.125
    vmulpd  %ymm8, %ymm7, %ymm7

    # store to dst: dst_row + k*8
    lea     (%r9,%rdi,8), %r14
    vmovupd %ymm7, (%r14)

    add     $4, %rdi
    dec     %r13
    jnz     .Lvec_loop

.Lscalar_start:
    # handle remaining k = rdi .. n-2
    mov     %rbx, %rax
    sub     $2, %rax            # n-2
    cmp     %rdi, %rax
    jl      .Lj_done

.Lscalar_loop:
    lea     (%r8,%rdi,8), %r14
    # Load center
    movsd   (%r14), %xmm0
    # Load and sum neighbors
    movsd   -8(%r14), %xmm1
    addsd   8(%r14), %xmm1
    # prev j
    mov     %r14, %rax
    sub     %r10, %rax
    addsd   (%rax), %xmm1
    # next j
    mov     %r14, %rax
    add     %r10, %rax
    addsd   (%rax), %xmm1
    # prev i
    mov     %r14, %rax
    sub     %r11, %rax
    addsd   (%rax), %xmm1
    # next i
    mov     %r14, %rax
    add     %r11, %rax
    addsd   (%rax), %xmm1

    # subtract 6*center
    mulsd   .Lconst_6(%rip), %xmm0
    subsd   %xmm0, %xmm1
    # multiply by 0.125
    mulsd   .Lconst_0125(%rip), %xmm1

    # store
    lea     (%r9,%rdi,8), %r14
    movsd   %xmm1, (%r14)

    inc     %rdi
    mov     %rbx, %rax
    sub     $2, %rax
    cmp     %rdi, %rax
    jge     .Lscalar_loop

.Lj_done:
    inc     %rsi
    jmp     .Lj_loop

.Lnext_i:
    inc     %rax
    jmp     .Li_loop

.Lkernel_done:
    ret

# Constants
.section .rodata
.align 8
.Lconst_6:
    .double 6.0
.align 8
.Lconst_0125:
    .double 0.125

# End of kernel

.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size   heat3d, .-heat3d
