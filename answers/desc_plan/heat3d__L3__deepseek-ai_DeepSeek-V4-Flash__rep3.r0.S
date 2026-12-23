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
    shl     $1, %rax        # n * 8  (n*5*2 = n*10, but we need n*8)
    # Fix: n*8 = n*8
    imul    $8, %rsi, %r10
    # r11 = n*n*8 (plane stride in bytes)
    imul    %rsi, %rsi, %rax
    imul    $8, %rax, %r11

    # Load 0.125 and 6.0 constants
    mov     $0x3FC0000000000000, %rax  # 0.125
    vmovq   %rax, %xmm0
    vbroadcastsd %xmm0, %ymm8

    mov     $0x4018000000000000, %rax  # 6.0
    vmovq   %rax, %xmm0
    vbroadcastsd %xmm0, %ymm9

    # r12 = source base (A), r13 = dest base (B)
    mov     %rdx, %r12
    mov     %rcx, %r13

    # r14 = tsteps counter
    mov     %rdi, %r14

.Ltstep_loop:
    # Phase 1: A -> B
    mov     %r12, %r15   # src base
    mov     %r13, %rbp   # dst base
    call    .Lheat_kernel

    # Phase 2: B -> A
    mov     %r13, %r15   # src base (B)
    mov     %r12, %rbp   # dst base (A)
    call    .Lheat_kernel

    dec     %r14
    jnz     .Ltstep_loop

    jmp     .Ldone

# ------------------------------------------------------------------
# Internal kernel: performs one full pass from source (r15) to dest (rbp)
# Handles all i, j, k interior points
.Lheat_kernel:
    # i loop: from 1 to n-2
    mov     $1, %rax
.Li_loop:
    cmp     %rbx, %rax
    jge     .Lkernel_done

    # Compute plane offsets
    imul    %r11, %rax, %rcx   # i * plane_stride
    add     %r15, %rcx         # source plane base
    add     %rbp, %rdx         # dest plane base (fix: compute separately)

    # Better: separate calculations
    mov     %r15, %rsi         # src plane base
    mov     %rbp, %rdi         # dst plane base
    imul    %r11, %rax, %r8
    add     %r8, %rsi
    add     %r8, %rdi

    # j loop: from 1 to n-2
    mov     $1, %rcx
.Lj_loop:
    cmp     %rbx, %rcx
    jge     .Lnext_i

    # Compute row starts
    mov     %rsi, %r8           # src row
    mov     %rdi, %r9           # dst row
    imul    %r10, %rcx, %rdx    # j * row_stride
    add     %rdx, %r8
    add     %rdx, %r9

    # k loop: process vectorized as much as possible
    # interior k = 1..n-2, vector of 4 doubles
    mov     $1, %rdx            # k index
    mov     %rbx, %r11          # n_usable = n-2
    sub     $2, %r11
    # number of full vectors = n_usable / 4
    mov     %r11, %rax
    shr     $2, %rax
    je      .Lscalar_remainder

    # vector loop
    xor     %r10, %r10          # vector counter
.Lvector_loop:
    cmp     %rax, %r10
    jge     .Lvector_done

    # Compute source address: row + k*8
    lea     (%r8,%rdx,8), %rsi   # src center
    # Load center
    vmovupd (%rsi), %ymm0

    # Load neighbors:
    # previous k (k-1)
    vmovupd -8(%rsi), %ymm1
    # next k (k+1)
    vmovupd 8(%rsi), %ymm2
    # previous j (row - n*8)
    vmovupd -%r10(%rsi), %ymm3    # fix: use %r10 (need different reg)
    # Actually compute: previous j row
    sub     %r10, %rsi           # save for later? better to compute directly

    # We will just compute addresses inline
    # prev j: src_row - row_stride
    lea     (%r8,%rdx,8), %rsi
    sub     %r10, %rsi           # subtract row_stride (need separate reg)

    # Let's rewrite this section more cleanly

    # We'll place vector code here with proper addressing

    # Source row start is in %r8, dest row start in %r9
    # k offset = %rdx*8 + %rdx*0 (we can use %rdx as index)

    # Vector loop body:
    # src_center = r8 + rdx*8
    # neighbors:
    #   left  = src_center - 8
    #   right = src_center + 8
    #   prev_j = src_center - r10
    #   next_j = src_center + r10
    #   prev_i = src_center - r11
    #   next_i = src_center + r11

    # Use temporary registers

    # We'll use r10 for row_stride, r11 for plane_stride here (but they were set earlier)
    # Better to save them before overwriting

    # This is getting complicated. Let me restructure cleanly.

    # Preserve original strides
    # r10 = row_stride (n*8)
    # r11 = plane_stride (n*n*8)

    # Keep those and use other regs for temporaries

    # Vector loop over k: process 4 doubles at a time
    # k starts at 1, increment by 4

    # Use rbx=n, r10=row_stride, r11=plane_stride

    # Registers:
    # r8 = src row start
    # r9 = dst row start
    # rdx = current k (1..n-2)
    # rax = number of full vectors

    # Load four center values
    lea     (%r8,%rdx,8), %rsi   # src_center
    vmovupd (%rsi), %ymm0        # center

    # left neighbor (k-1)
    vmovupd -8(%rsi), %ymm1
    # right neighbor (k+1)
    vmovupd 8(%rsi), %ymm2

    # previous j (row - row_stride)
    lea     -%r10(%rsi), %rcx
    vmovupd (%rcx), %ymm3

    # next j (row + row_stride)
    lea     (%rsi,%r10), %rcx
    vmovupd (%rcx), %ymm4

    # previous i (plane - plane_stride)
    lea     -%r11(%rsi), %rcx
    vmovupd (%rcx), %ymm5

    # next i (plane + plane_stride)
    lea     (%rsi,%r11), %rcx
    vmovupd (%rcx), %ymm6

    # sum = prefix sum of neighbors
    vaddpd  %ymm1, %ymm0, %ymm7      # sum = center + left
    vaddpd  %ymm2, %ymm7, %ymm7      # sum += right
    vaddpd  %ymm3, %ymm7, %ymm7      # sum += prev_j
    vaddpd  %ymm4, %ymm7, %ymm7      # sum += next_j
    vaddpd  %ymm5, %ymm7, %ymm7      # sum += prev_i
    vaddpd  %ymm6, %ymm7, %ymm7      # sum += next_i

    # subtract 6*center
    vmulpd  %ymm9, %ymm0, %ymm0      # 6*center
    vsubpd  %ymm0, %ymm7, %ymm7      # sum - 6*center

    # multiply by 0.125
    vmulpd  %ymm8, %ymm7, %ymm7

    # store to destination
    lea     (%r9,%rdx,8), %rdi       # dst_center
    vmovupd %ymm7, (%rdi)

    # advance k by 4
    add     $4, %rdx
    inc     %r10
    cmp     %rax, %r10
    jl      .Lvector_loop

.Lvector_done:
    # remainder: process scalar elements
    # rdx now is k after vector loop
    # compute remaining = n-2 - (rdx-1)
    # Actually we want to process k = rdx..n-2
    mov     %rbx, %rax
    sub     $2, %rax          # n-2 (max k index)
    cmp     %rdx, %rax
    jl      .Lj_done

.Lscalar_loop:
    # process one k
    lea     (%r8,%rdx,8), %rsi
    movsd   (%rsi), %xmm0
    # neighbors with scalar
    movsd   -8(%rsi), %xmm1
    movsd   8(%rsi), %xmm2
    movsd   -%r10(%rsi), %xmm3   # prev j (but r10 was incremented...)
    # This is broken; we need to restore r10

    # This entire approach needs fixing. Let me rewrite the whole kernel.

    # The problem is we lost original strides. Let me use dedicated registers.

    # It's better to recompute this entire kernel.

    # I'm going to rewrite from scratch:

.Lheat_kernel_clean:
    # At entry: r15 = src base, rbp = dst base
    # rbx = n, r10 = row_stride, r11 = plane_stride

    # i = 1
    mov     $1, %rax

.Li_clean:
    cmp     %rbx, %rax
    jge     .Lkernel_done

    # compute src_plane_start = r15 + i*r11
    mov     %rax, %rcx
    imul    %r11, %rcx
    add     %r15, %rcx          # src_plane

    mov     %rax, %rdx
    imul    %r11, %rdx
    add     %rbp, %rdx          # dst_plane

    # j = 1
    mov     $1, %rsi

.Lj_clean:
    cmp     %rbx, %rsi
    jge     .Lnext_i_clean

    # src_row = src_plane + j*r10
    mov     %rsi, %r8
    imul    %r10, %r8
    add     %rcx, %r8           # src_row

    mov     %rsi, %r9
    imul    %r10, %r9
    add     %rdx, %r9           # dst_row

    # k = 1
    mov     $1, %rdi

    # vectorized part: process 4 doubles at a time
    # number of full vectors = (n-2)/4
    mov     %rbx, %rax
    sub     $2, %rax            # n-2
    shr     $2, %rax            # /4
    test    %rax, %rax
    jz      .Lscalar_clean

    # save vector count in r13
    mov     %rax, %r13

.Lvec_clean:
    # load center
    lea     (%r8,%rdi,8), %r14
    vmovupd (%r14), %ymm0

    # left (k-1)
    vmovupd -8(%r14), %ymm1
    # right (k+1)
    vmovupd 8(%r14), %ymm2

    # prev j
    vmovupd -%r10(%r14), %ymm3
    # next j
    vmovupd (%r14,%r10), %ymm4

    # prev i
    vmovupd -%r11(%r14), %ymm5
    # next i
    vmovupd (%r14,%r11), %ymm6

    # sum neighbors
    vaddpd  %ymm1, %ymm0, %ymm7
    vaddpd  %ymm2, %ymm7, %ymm7
    vaddpd  %ymm3, %ymm7, %ymm7
    vaddpd  %ymm4, %ymm7, %ymm7
    vaddpd  %ymm5, %ymm7, %ymm7
    vaddpd  %ymm6, %ymm7, %ymm7

    # 6*center
    vmulpd  %ymm9, %ymm0, %ymm0
    vsubpd  %ymm0, %ymm7, %ymm7

    # *0.125
    vmulpd  %ymm8, %ymm7, %ymm7

    # store
    lea     (%r9,%rdi,8), %r14
    vmovupd %ymm7, (%r14)

    add     $4, %rdi
    dec     %r13
    jnz     .Lvec_clean

.Lscalar_clean:
    # handle remaining k = rdi .. n-2
    mov     %rbx, %rax
    sub     $2, %rax            # n-2
    cmp     %rdi, %rax
    jl      .Lj_done_clean

.Lscalar_loop_clean:
    lea     (%r8,%rdi,8), %r14
    movsd   (%r14), %xmm0       # center

    movsd   -8(%r14), %xmm1
    movsd   8(%r14), %xmm2
    movsd   -%r10(%r14), %xmm3
    movsd   (%r14,%r10), %xmm4
    movsd   -%r11(%r14), %xmm5
    movsd   (%r14,%r11), %xmm6

    # sum scalar
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0
    addsd   %xmm5, %xmm0
    addsd   %xmm6, %xmm0

    # 6*center
    movsd   6.0(%rip), %xmm1
    mulsd   %xmm1, %xmm0
    # This is wrong; we need to subtract 6*center.

    # Let's do it differently:
    # Load center again
    movsd   (%r14), %xmm0
    # sum neighbors (without center)
    movsd   -8(%r14), %xmm1
    addsd   8(%r14), %xmm1
    addsd   -%r10(%r14), %xmm1
    addsd   (%r14,%r10), %xmm1
    addsd   -%r11(%r14), %xmm1
    addsd   (%r14,%r11), %xmm1
    # subtract 6*center
    movsd   6.0(%rip), %xmm2
    mulsd   %xmm2, %xmm0
    subsd   %xmm0, %xmm1
    # multiply by 0.125
    movsd   0.125(%rip), %xmm2
    mulsd   %xmm2, %xmm1
    # store
    lea     (%r9,%rdi,8), %r14
    movsd   %xmm1, (%r14)

    inc     %rdi
    mov     %rbx, %rax
    sub     $2, %rax
    cmp     %rdi, %rax
    jge     .Lscalar_loop_clean

.Lj_done_clean:
    inc     %rsi
    jmp     .Lj_clean

.Lnext_i_clean:
    inc     %rax
    jmp     .Li_clean

.Lkernel_done:
    ret

# Constants
.section .rodata
.align 8
.sixpointzero:   .double  6.0
.align 8
.onepointtwofive:  .double  0.125

# end of kernel

.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size   heat3d, .-heat3d
