.section .rodata
.align 32
six: .double 6.0

.section .text
.globl cg
.type cg, @function

# Macro for apply operation: computes v = A*u where A is 7-point stencil
# Arguments: %1 = u base pointer, %2 = v base pointer
# Uses registers: rax, rbx, rcx, rdx, rsi, rdi, r8, r9, r10, r11, ymm0-ymm10, ymm15
# Stack frame offsets (relative to %rbp):
#   -8: nx, -16: ny, -24: nz, -32: stride_i8, -40: stride_j8, -48: nz8, -56: nz8_minus_32
#   -64: u_i, -72: v_i, -80: i, -88: j, -96: u_row, -104: v_row
#   -112: u_im1_base, -120: u_ip1_base, -128: u_jm1_base, -136: u_jp1_base
.macro APPLY u_base, v_base
    # Save base pointers for this call
    mov \u_base, %rax
    mov %rax, -64(%rbp)       # u_i
    mov \v_base, %rax
    mov %rax, -72(%rbp)       # v_i

    # Load nx
    mov -8(%rbp), %rax        # nx
    mov %rax, -80(%rbp)       # i = 0
    test %rax, %rax
    jz 1f

.Li_loop\@:
    # Load u_i, v_i for current i-slice
    mov -64(%rbp), %rsi       # u_row = u_i
    mov -72(%rbp), %rdi       # v_row = v_i
    xor %r10, %r10            # j = 0
    mov %r10, -88(%rbp)

.Lj_loop\@:
    # Compute neighbor base pointers for this row
    # u_im1_base = (i>0) ? u_row - stride_i8 : 0
    mov -80(%rbp), %rax       # i
    test %rax, %rax
    jz .Lno_im1\@
    mov -32(%rbp), %rdx       # stride_i8
    lea -%rdx(%rsi), %rax
    mov %rax, -112(%rbp)      # u_im1_base
    jmp .Lafter_im1\@
.Lno_im1\@:
    movq $0, -112(%rbp)
.Lafter_im1\@:

    # u_ip1_base = (i<nx-1) ? u_row + stride_i8 : 0
    mov -8(%rbp), %rax        # nx
    dec %rax                  # nx-1
    cmp -80(%rbp), %rax       # compare with i
    jl .Lno_ip1\@
    mov -32(%rbp), %rdx       # stride_i8
    lea %rdx(%rsi), %rax
    mov %rax, -120(%rbp)      # u_ip1_base
    jmp .Lafter_ip1\@
.Lno_ip1\@:
    movq $0, -120(%rbp)
.Lafter_ip1\@:

    # u_jm1_base = (j>0) ? u_row - stride_j8 : 0
    mov -88(%rbp), %rax       # j
    test %rax, %rax
    jz .Lno_jm1\@
    mov -40(%rbp), %rdx       # stride_j8
    lea -%rdx(%rsi), %rax
    mov %rax, -128(%rbp)      # u_jm1_base
    jmp .Lafter_jm1\@
.Lno_jm1\@:
    movq $0, -128(%rbp)
.Lafter_jm1\@:

    # u_jp1_base = (j<ny-1) ? u_row + stride_j8 : 0
    mov -16(%rbp), %rax       # ny
    dec %rax                  # ny-1
    cmp -88(%rbp), %rax       # compare with j
    jl .Lno_jp1\@
    mov -40(%rbp), %rdx       # stride_j8
    lea %rdx(%rsi), %rax
    mov %rax, -136(%rbp)      # u_jp1_base
    jmp .Lafter_jp1\@
.Lno_jp1\@:
    movq $0, -136(%rbp)
.Lafter_jp1\@:

    # Vectorized loop over k
    mov -56(%rbp), %rax       # nz8_minus_32
    mov $32, %rcx             # byte offset = 32 (start at k=4)
    cmp %rcx, %rax
    jl .Lvec_done\@

.Lvec_loop\@:
    # Load center, left, right
    vmovupd (%rsi,%rcx), %ymm4        # center
    vmovupd -32(%rsi,%rcx), %ymm5     # left (k-4)
    vmovupd 32(%rsi,%rcx), %ymm6      # right (k+4)

    # Load im1
    mov -112(%rbp), %rdx
    test %rdx, %rdx
    jz .Lvec_no_im1\@
    vmovupd (%rdx,%rcx), %ymm7
    jmp .Lvec_after_im1\@
.Lvec_no_im1\@:
    vxorpd %ymm7, %ymm7, %ymm7
.Lvec_after_im1\@:

    # Load ip1
    mov -120(%rbp), %rdx
    test %rdx, %rdx
    jz .Lvec_no_ip1\@
    vmovupd (%rdx,%rcx), %ymm8
    jmp .Lvec_after_ip1\@
.Lvec_no_ip1\@:
    vxorpd %ymm8, %ymm8, %ymm8
.Lvec_after_ip1\@:

    # Load jm1
    mov -128(%rbp), %rdx
    test %rdx, %rdx
    jz .Lvec_no_jm1\@
    vmovupd (%rdx,%rcx), %ymm9
    jmp .Lvec_after_jm1\@
.Lvec_no_jm1\@:
    vxorpd %ymm9, %ymm9, %ymm9
.Lvec_after_jm1\@:

    # Load jp1
    mov -136(%rbp), %rdx
    test %rdx, %rdx
    jz .Lvec_no_jp1\@
    vmovupd (%rdx,%rcx), %ymm10
    jmp .Lvec_after_jp1\@
.Lvec_no_jp1\@:
    vxorpd %ymm10, %ymm10, %ymm10
.Lvec_after_jp1\@:

    # Compute 6*center - left - right - im1 - ip1 - jm1 - jp1
    vmulpd %ymm15, %ymm4, %ymm4
    vsubpd %ymm5, %ymm4, %ymm4
    vsubpd %ymm6, %ymm4, %ymm4
    vsubpd %ymm7, %ymm4, %ymm4
    vsubpd %ymm8, %ymm4, %ymm4
    vsubpd %ymm9, %ymm4, %ymm4
    vsubpd %ymm10, %ymm4, %ymm4
    vmovupd %ymm4, (%rdi,%rcx)

    add $32, %rcx
    cmp %rcx, %rax
    jge .Lvec_loop\@

.Lvec_done\@:
    # Scalar loop for k=0,1,2,3 and remainder
    mov -48(%rbp), %rdx       # nz8 (total bytes)
    xor %rcx, %rcx            # byte offset = 0

.Lscalar_loop\@:
    cmp %rcx, %rdx
    jle .Lscalar_done\@

    vmovsd (%rsi,%rcx), %xmm0
    vmulsd %xmm15, %xmm0, %xmm0   # 6*center

    # left neighbor
    test %rcx, %rcx
    jz .Lno_left\@
    vmovsd -8(%rsi,%rcx), %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
.Lno_left\@:

    # right neighbor
    lea 8(%rcx), %r8
    cmp %r8, %rdx
    jle .Lno_right\@
    vmovsd 8(%rsi,%rcx), %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
.Lno_right\@:

    # im1
    mov -112(%rbp), %r8
    test %r8, %r8
    jz .Lno_im1_s\@
    vmovsd (%r8,%rcx), %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
.Lno_im1_s\@:

    # ip1
    mov -120(%rbp), %r8
    test %r8, %r8
    jz .Lno_ip1_s\@
    vmovsd (%r8,%rcx), %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
.Lno_ip1_s\@:

    # jm1
    mov -128(%rbp), %r8
    test %r8, %r8
    jz .Lno_jm1_s\@
    vmovsd (%r8,%rcx), %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
.Lno_jm1_s\@:

    # jp1
    mov -136(%rbp), %r8
    test %r8, %r8
    jz .Lno_jp1_s\@
    vmovsd (%r8,%rcx), %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
.Lno_jp1_s\@:

    vmovsd %xmm0, (%rdi,%rcx)
    add $8, %rcx
    jmp .Lscalar_loop\@

.Lscalar_done\@:
    # Next row (j++)
    mov -40(%rbp), %rdx       # stride_j8
    add %rdx, %rsi
    add %rdx, %rdi
    inc -88(%rbp)             # j++
    mov -16(%rbp), %rax       # ny
    cmp -88(%rbp), %rax
    jg .Lj_loop\@

    # Next i-slice (i++)
    mov -32(%rbp), %rdx       # stride_i8
    mov -64(%rbp), %rax
    add %rdx, %rax
    mov %rax, -64(%rbp)       # u_i += stride_i8
    mov -72(%rbp), %rax
    add %rdx, %rax
    mov %rax, -72(%rbp)       # v_i += stride_i8
    inc -80(%rbp)             # i++
    mov -8(%rbp), %rax        # nx
    cmp -80(%rbp), %rax
    jg .Li_loop\@

1:
.endm

cg:
    # Prologue: save callee-saved registers
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    mov %rsp, %rbp
    sub $144, %rsp            # stack frame for local variables

    # Arguments: rdi=nx, rsi=ny, rdx=nz, rcx=iters, r8=b, r9=x, [rbp+16]=work (after pushes)
    mov 16(%rbp), %r10        # work (7th arg on stack)

    # n = nx * ny * nz
    mov %rdi, %rax
    imul %rsi, %rax
    imul %rdx, %rax
    mov %rax, %r11            # n (total elements)

    # Compute n8 = n * 8
    lea (%r11,%r11,8), %rax   # n * 9? No, we want n*8. Use shift.
    # Better:
    mov %r11, %rax
    shl $3, %rax              # n8 = n * 8
    mov %rax, %r15            # n8

    # r, p, q pointers in work array
    mov %r10, %r12            # r = work
    add %r15, %r10            # work + n8
    mov %r10, %r13            # p = work + n8
    add %r15, %r10            # work + 2*n8
    mov %r10, %r14            # q = work + 2*n8

    # Save nx, ny, nz
    mov %rdi, -8(%rbp)        # nx
    mov %rsi, -16(%rbp)       # ny
    mov %rdx, -24(%rbp)       # nz

    # Compute strides
    mov %rsi, %rax
    imul %rdx, %rax           # ny*nz = stride_i (elements)
    mov %rax, %rbx            # stride_i
    # stride_i8 = stride_i * 8
    mov %rbx, %rax
    shl $3, %rax
    mov %rax, -32(%rbp)       # stride_i8

    # stride_j8 = nz * 8
    mov %rdx, %rax
    shl $3, %rax
    mov %rax, -40(%rbp)       # stride_j8
    mov %rax, -48(%rbp)       # nz8 (total bytes per row)

    # nz8_minus_32 = nz8 - 32
    sub $32, %rax
    mov %rax, -56(%rbp)       # nz8_minus_32

    # Save iters
    mov %rcx, -60(%rbp)       # iters (4 bytes, but use 8 for alignment)

    # Load constant 6.0 into ymm15
    vbroadcastsd six(%rip), %ymm15

    # First apply: x -> q
    APPLY %r9, %r14

    # r = b - q (vectorized)
    mov %r8, %rsi             # b
    mov %r14, %rdi            # q
    mov %r12, %rdx            # r
    mov %r11, %rax
    shr $2, %rax              # n/4
    mov %rax, %r10
    xor %rax, %rax
    test %r10, %r10
    jz .Lscalar_sub_start
.Lvec_sub:
    vmovupd (%rsi,%rax), %ymm0
    vmovupd (%rdi,%rax), %ymm1
    vsubpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rdx,%rax)
    add $32, %rax
    dec %r10
    jnz .Lvec_sub
.Lscalar_sub_start:
    mov %r11, %r10
    and $3, %r10              # remainder
    jz .Lsub_done
    lea (%rsi,%rax), %rsi
    lea (%rdi,%rax), %rdi
    lea (%rdx,%rax), %rdx
.Lscalar_sub:
    vmovsd (%rsi), %xmm0
    vmovsd (%rdi), %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%rdx)
    add $8, %rsi
    add $8, %rdi
    add $8, %rdx
    dec %r10
    jnz .Lscalar_sub
.Lsub_done:

    # p = r (vectorized copy)
    mov %r12, %rsi
    mov %r13, %rdi
    mov %r11, %rax
    shr $2, %rax
    mov %rax, %r10
    xor %rax, %rax
    test %r10, %r10
    jz .Lscalar_copy_start
.Lvec_copy:
    vmovupd (%rsi,%rax), %ymm0
    vmovupd %ymm0, (%rdi,%rax)
    add $32, %rax
    dec %r10
    jnz .Lvec_copy
.Lscalar_copy_start:
    mov %r11, %r10
    and $3, %r10
    jz .Lcopy_done
    lea (%rsi,%rax), %rsi
    lea (%rdi,%rax), %rdi
.Lscalar_copy:
    vmovsd (%rsi), %xmm0
    vmovsd %xmm0, (%rdi)
    add $8, %rsi
    add $8, %rdi
    dec %r10
    jnz .Lscalar_copy
.Lcopy_done:

    # rr = dot(r, r) (vectorized)
    mov %r12, %rsi
    mov %r11, %rax
    shr $2, %rax
    mov %rax, %r10
    xor %rax, %rax
    vxorpd %ymm0, %ymm0, %ymm0
    test %r10, %r10
    jz .Lscalar_dot_rr_start
.Lvec_dot_rr:
    vmovupd (%rsi,%rax), %ymm1
    vmulpd %ymm1, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    add $32, %rax
    dec %r10
    jnz .Lvec_dot_rr
.Lscalar_dot_rr_start:
    # Horizontal sum of ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    mov %r11, %r10
    and $3, %r10
    jz .Ldot_rr_done
    lea (%rsi,%rax), %rsi
.Lscalar_dot_rr:
    vmovsd (%rsi), %xmm1
    vmulsd %xmm1, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    add $8, %rsi
    dec %r10
    jnz .Lscalar_dot_rr
.Ldot_rr_done:
    # rr in xmm0

    # Main iteration loop
    mov -60(%rbp), %rcx       # iters
    test %rcx, %rcx
    jz .Lmain_done

.Lmain_loop:
    # apply(p, q)
    APPLY %r13, %r14

    # dot(p, q)
    mov %r13, %rsi
    mov %r14, %rdi
    mov %r11, %rax
    shr $2, %rax
    mov %rax, %r10
    xor %rax, %rax
    vxorpd %ymm1, %ymm1, %ymm1
    test %r10, %r10
    jz .Lscalar_dot_pq_start
.Lvec_dot_pq:
    vmovupd (%rsi,%rax), %ymm2
    vmovupd (%rdi,%rax), %ymm3
    vmulpd %ymm2, %ymm3, %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    add $32, %rax
    dec %r10
    jnz .Lvec_dot_pq
.Lscalar_dot_pq_start:
    vextractf128 $1, %ymm1, %xmm2
    vaddpd %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    mov %r11, %r10
    and $3, %r10
    jz .Ldot_pq_done
    lea (%rsi,%rax), %rsi
    lea (%rdi,%rax), %rdi
.Lscalar_dot_pq:
    vmovsd (%rsi), %xmm2
    vmovsd (%rdi), %xmm3
    vmulsd %xmm2, %xmm3, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    add $8, %rsi
    add $8, %rdi
    dec %r10
    jnz .Lscalar_dot_pq
.Ldot_pq_done:
    # dot(p,q) in xmm1
    vmovsd %xmm0, %xmm2       # save rr
    vdivsd %xmm1, %xmm0, %xmm1    # alpha = rr / dot(p,q)

    # x += alpha * p
    vbroadcastsd %xmm1, %ymm1
    mov %r9, %rsi             # x
    mov %r13, %rdi            # p
    mov %r11, %rax
    shr $2, %rax
    mov %rax, %r10
    xor %rax, %rax
    test %r10, %r10
    jz .Lscalar_axpy_x_start
.Lvec_axpy_x:
    vmovupd (%rdi,%rax), %ymm0
    vmulpd %ymm1, %ymm0, %ymm0
    vaddpd (%rsi,%rax), %ymm0, %ymm0
    vmovupd %ymm0, (%rsi,%rax)
    add $32, %rax
    dec %r10
    jnz .Lvec_axpy_x
.Lscalar_axpy_x_start:
    mov %r11, %r10
    and $3, %r10
    jz .Laxpy_x_done
    lea (%rsi,%rax), %rsi
    lea (%rdi,%rax), %rdi
.Lscalar_axpy_x:
    vmovsd (%rdi), %xmm0
    vmulsd %xmm1, %xmm0, %xmm0
    vaddsd (%rsi), %xmm0, %xmm0
    vmovsd %xmm0, (%rsi)
    add $8, %rsi
    add $8, %rdi
    dec %r10
    jnz .Lscalar_axpy_x
.Laxpy_x_done:

    # r -= alpha * q
    mov %r12, %rsi            # r
    mov %r14, %rdi            # q
    mov %r11, %rax
    shr $2, %rax
    mov %rax, %r10
    xor %rax, %rax
    test %r10, %r10
    jz .Lscalar_axpy_r_start
.Lvec_axpy_r:
    vmovupd (%rsi,%rax), %ymm2
    vmovupd (%rdi,%rax), %ymm0
    vmulpd %ymm1, %ymm0, %ymm0
    vsubpd %ymm0, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi,%rax)
    add $32, %rax
    dec %r10
    jnz .Lvec_axpy_r
.Lscalar_axpy_r_start:
    mov %r11, %r10
    and $3, %r10
    jz .Laxpy_r_done
    lea (%rsi,%rax), %rsi
    lea (%rdi,%rax), %rdi
.Lscalar_axpy_r:
    vmovsd (%rdi), %xmm0
    vmulsd %xmm1, %xmm0, %xmm0
    vsubsd (%rsi), %xmm0, %xmm0
    vmovsd %xmm0, (%rsi)
    add $8, %rsi
    add $8, %rdi
    dec %r10
    jnz .Lscalar_axpy_r
.Laxpy_r_done:

    # rr_new = dot(r, r)
    mov %r12, %rsi
    mov %r11, %rax
    shr $2, %rax
    mov %rax, %r10
    xor %rax, %rax
    vxorpd %ymm0, %ymm0, %ymm0
    test %r10, %r10
    jz .Lscalar_dot_rr2_start
.Lvec_dot_rr2:
    vmovupd (%rsi,%rax), %ymm1
    vmulpd %ymm1, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    add $32, %rax
    dec %r10
    jnz .Lvec_dot_rr2
.Lscalar_dot_rr2_start:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    mov %r11, %r10
    and $3, %r10
    jz .Ldot_rr2_done
    lea (%rsi,%rax), %rsi
.Lscalar_dot_rr2:
    vmovsd (%rsi), %xmm1
    vmulsd %xmm1, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    add $8, %rsi
    dec %r10
    jnz .Lscalar_dot_rr2
.Ldot_rr2_done:
    # rr_new in xmm0, rr in xmm2
    vdivsd %xmm2, %xmm0, %xmm2    # beta = rr_new / rr
    # rr_new becomes rr (already in xmm0)

    # p = r + beta * p
    vbroadcastsd %xmm2, %ymm2
    mov %r12, %rsi            # r
    mov %r13, %rdi            # p
    mov %r11, %rax
    shr $2, %rax
    mov %rax, %r10
    xor %rax, %rax
    test %r10, %r10
    jz .Lscalar_p_update_start
.Lvec_p_update:
    vmovupd (%rdi,%rax), %ymm0
    vmulpd %ymm2, %ymm0, %ymm0
    vaddpd (%rsi,%rax), %ymm0, %ymm0
    vmovupd %ymm0, (%rdi,%rax)
    add $32, %rax
    dec %r10
    jnz .Lvec_p_update
.Lscalar_p_update_start:
    mov %r11, %r10
    and $3, %r10
    jz .Lp_update_done
    lea (%rsi,%rax), %rsi
    lea (%rdi,%rax), %rdi
.Lscalar_p_update:
    vmovsd (%rdi), %xmm0
    vmulsd %xmm2, %xmm0, %xmm0
    vaddsd (%rsi), %xmm0, %xmm0
    vmovsd %xmm0, (%rdi)
    add $8, %rsi
    add $8, %rdi
    dec %r10
    jnz .Lscalar_p_update
.Lp_update_done:

    dec %rcx
    jnz .Lmain_loop

.Lmain_done:
    # Result in xmm0 (rr)
    add $144, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

.size cg, .-cg
