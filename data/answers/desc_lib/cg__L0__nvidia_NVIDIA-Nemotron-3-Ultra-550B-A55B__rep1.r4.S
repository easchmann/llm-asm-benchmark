.section .rodata
.align 32
six: .double 6.0

.section .text
.globl cg
.type cg, @function

# Macro for apply operation: computes v = A*u where A is 7-point stencil
# Arguments: \u_base = u base pointer, \v_base = v base pointer
# Uses registers: rax, rdx, rsi, rdi, r8, r9, ymm0-ymm10, ymm15
# Preserves: rbx, rcx, r10, r11, r12, r13, r14, r15, rbp
# Stack frame offsets (relative to %rbp):
#   -8: nx, -16: ny, -24: nz, -32: stride_i8, -40: stride_j8, -48: nz8, -56: nz8_minus_32
#   -60: iters, -64: u_i, -72: v_i, -80: i, -88: j
#   -112: u_im1_base, -120: u_ip1_base, -128: u_jm1_base, -136: u_jp1_base
.macro APPLY u_base, v_base
    mov \u_base, %rax
    mov %rax, -64(%rbp)       # u_i
    mov \v_base, %rax
    mov %rax, -72(%rbp)       # v_i

    mov -8(%rbp), %rax        # nx
    mov %rax, -80(%rbp)       # i = 0
    test %rax, %rax
    jz 9f

.Li_loop\@:
    mov -64(%rbp), %rsi       # u_row = u_i
    mov -72(%rbp), %rdi       # v_row = v_i
    xor %rax, %rax
    mov %rax, -88(%rbp)       # j = 0

.Lj_loop\@:
    # u_im1_base = (i>0) ? u_row - stride_i8 : 0
    mov -80(%rbp), %rax       # i
    test %rax, %rax
    jz .Lno_im1\@
    mov -32(%rbp), %rdx       # stride_i8
    lea -%rdx(%rsi), %rax
    mov %rax, -112(%rbp)
    jmp .Lafter_im1\@
.Lno_im1\@:
    xor %rax, %rax
    mov %rax, -112(%rbp)
.Lafter_im1\@:

    # u_ip1_base = (i<nx-1) ? u_row + stride_i8 : 0
    mov -8(%rbp), %rax        # nx
    dec %rax                  # nx-1
    cmp -80(%rbp), %rax
    jl .Lno_ip1\@
    mov -32(%rbp), %rdx
    lea %rdx(%rsi), %rax
    mov %rax, -120(%rbp)
    jmp .Lafter_ip1\@
.Lno_ip1\@:
    xor %rax, %rax
    mov %rax, -120(%rbp)
.Lafter_ip1\@:

    # u_jm1_base = (j>0) ? u_row - stride_j8 : 0
    mov -88(%rbp), %rax       # j
    test %rax, %rax
    jz .Lno_jm1\@
    mov -40(%rbp), %rdx
    lea -%rdx(%rsi), %rax
    mov %rax, -128(%rbp)
    jmp .Lafter_jm1\@
.Lno_jm1\@:
    xor %rax, %rax
    mov %rax, -128(%rbp)
.Lafter_jm1\@:

    # u_jp1_base = (j<ny-1) ? u_row + stride_j8 : 0
    mov -16(%rbp), %rax       # ny
    dec %rax
    cmp -88(%rbp), %rax
    jl .Lno_jp1\@
    mov -40(%rbp), %rdx
    lea %rdx(%rsi), %rax
    mov %rax, -136(%rbp)
    jmp .Lafter_jp1\@
.Lno_jp1\@:
    xor %rax, %rax
    mov %rax, -136(%rbp)
.Lafter_jp1\@:

    # Vectorized loop over k (4 doubles per iteration)
    mov -56(%rbp), %rax       # nz8_minus_32
    mov $32, %r8              # byte offset = 32 (start at k=4)
    cmp %r8, %rax
    jl .Lvec_done\@

.Lvec_loop\@:
    vmovupd 0(%rsi, %r8, 1), %ymm4        # center
    vmovupd -32(%rsi, %r8, 1), %ymm5      # left (k-4)
    vmovupd 32(%rsi, %r8, 1), %ymm6       # right (k+4)

    mov -112(%rbp), %rdx
    test %rdx, %rdx
    jz .Lvec_no_im1\@
    vmovupd 0(%rdx, %r8, 1), %ymm7
    jmp .Lvec_after_im1\@
.Lvec_no_im1\@:
    vxorpd %ymm7, %ymm7, %ymm7
.Lvec_after_im1\@:

    mov -120(%rbp), %rdx
    test %rdx, %rdx
    jz .Lvec_no_ip1\@
    vmovupd 0(%rdx, %r8, 1), %ymm8
    jmp .Lvec_after_ip1\@
.Lvec_no_ip1\@:
    vxorpd %ymm8, %ymm8, %ymm8
.Lvec_after_ip1\@:

    mov -128(%rbp), %rdx
    test %rdx, %rdx
    jz .Lvec_no_jm1\@
    vmovupd 0(%rdx, %r8, 1), %ymm9
    jmp .Lvec_after_jm1\@
.Lvec_no_jm1\@:
    vxorpd %ymm9, %ymm9, %ymm9
.Lvec_after_jm1\@:

    mov -136(%rbp), %rdx
    test %rdx, %rdx
    jz .Lvec_no_jp1\@
    vmovupd 0(%rdx, %r8, 1), %ymm10
    jmp .Lvec_after_jp1\@
.Lvec_no_jp1\@:
    vxorpd %ymm10, %ymm10, %ymm10
.Lvec_after_jp1\@:

    vmulpd %ymm15, %ymm4, %ymm4
    vsubpd %ymm5, %ymm4, %ymm4
    vsubpd %ymm6, %ymm4, %ymm4
    vsubpd %ymm7, %ymm4, %ymm4
    vsubpd %ymm8, %ymm4, %ymm4
    vsubpd %ymm9, %ymm4, %ymm4
    vsubpd %ymm10, %ymm4, %ymm4
    vmovupd %ymm4, 0(%rdi, %r8, 1)

    add $32, %r8
    cmp %r8, %rax
    jge .Lvec_loop\@

.Lvec_done\@:
    # Scalar loop for k=0,1,2,3 and remainder
    mov -48(%rbp), %rax       # nz8 (total bytes)
    xor %r9, %r9              # byte offset = 0

.Lscalar_loop\@:
    cmp %r9, %rax
    jle .Lscalar_done\@

    vmovsd 0(%rsi, %r9, 1), %xmm0
    vmulsd %xmm15, %xmm0, %xmm0   # 6*center

    # left neighbor
    test %r9, %r9
    jz .Lno_left\@
    vmovsd -8(%rsi, %r9, 1), %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
.Lno_left\@:

    # right neighbor
    lea 8(%r9), %rdx
    cmp %rdx, %rax
    jle .Lno_right\@
    vmovsd 8(%rsi, %r9, 1), %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
.Lno_right\@:

    # im1
    mov -112(%rbp), %rdx
    test %rdx, %rdx
    jz .Lno_im1_s\@
    vmovsd 0(%rdx, %r9, 1), %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
.Lno_im1_s\@:

    # ip1
    mov -120(%rbp), %rdx
    test %rdx, %rdx
    jz .Lno_ip1_s\@
    vmovsd 0(%rdx, %r9, 1), %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
.Lno_ip1_s\@:

    # jm1
    mov -128(%rbp), %rdx
    test %rdx, %rdx
    jz .Lno_jm1_s\@
    vmovsd 0(%rdx, %r9, 1), %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
.Lno_jm1_s\@:

    # jp1
    mov -136(%rbp), %rdx
    test %rdx, %rdx
    jz .Lno_jp1_s\@
    vmovsd 0(%rdx, %r9, 1), %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
.Lno_jp1_s\@:

    vmovsd %xmm0, 0(%rdi, %r9, 1)
    add $8, %r9
    jmp .Lscalar_loop\@

.Lscalar_done\@:
    # Next row (j++)
    mov -40(%rbp), %rdx
    add %rdx, %rsi
    add %rdx, %rdi
    inc -88(%rbp)
    mov -16(%rbp), %rax
    cmp -88(%rbp), %rax
    jg .Lj_loop\@

    # Next i-slice (i++)
    mov -32(%rbp), %rdx
    mov -64(%rbp), %rax
    add %rdx, %rax
    mov %rax, -64(%rbp)
    mov -72(%rbp), %rax
    add %rdx, %rax
    mov %rax, -72(%rbp)
    inc -80(%rbp)
    mov -8(%rbp), %rax
    cmp -80(%rbp), %rax
    jg .Li_loop\@

9:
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
    mov %rcx, -60(%rbp)       # iters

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
    vmovupd 0(%rsi,%rax), %ymm0
    vmovupd 0(%rdi,%rax), %ymm1
    vsubpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, 0(%rdx,%rax)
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
    vmovsd 0(%rsi), %xmm0
    vmovsd 0(%rdi), %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, 0(%rdx)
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
    vmovupd 0(%rsi,%rax), %ymm0
    vmovupd %ymm0, 0(%rdi,%rax)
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
    vmovsd 0(%rsi), %xmm0
    vmovsd %xmm0, 0(%rdi)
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
    vmovupd 0(%rsi,%rax), %ymm1
    vmulpd %ymm1, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    add $32, %rax
    dec %r10
    jnz .Lvec_dot_rr
.Lscalar_dot_rr_start:
    # Horizontal sum of ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm0
    mov %r11, %r10
    and $3, %r10
    jz .Ldot_rr_done
    lea (%rsi,%rax), %rsi
.Lscalar_dot_rr:
    vmovsd 0(%rsi), %xmm1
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
    vmovupd 0(%rsi,%rax), %ymm2
    vmovupd 0(%rdi,%rax), %ymm3
    vmulpd %ymm2, %ymm3, %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    add $32, %rax
    dec %r10
    jnz .Lvec_dot_pq
.Lscalar_dot_pq_start:
    vextractf128 $1, %ymm1, %xmm2
    vaddpd %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm1
    mov %r11, %r10
    and $3, %r10
    jz .Ldot_pq_done
    lea (%rsi,%rax), %rsi
    lea (%rdi,%rax), %rdi
.Lscalar_dot_pq:
    vmovsd 0(%rsi), %xmm2
    vmovsd 0(%rdi), %xmm3
    vmulsd %xmm2, %xmm3, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    add $8, %rsi
    add $8, %rdi
    dec %r10
    jnz .Lscalar_dot_pq
.Ldot_pq_done:
    # dot(p,q) in xmm1
    vmovapd %xmm0, %xmm2       # save rr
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
    vmovupd 0(%rdi,%rax), %ymm0
    vmulpd %ymm1, %ymm0, %ymm0
    vaddpd 0(%rsi,%rax), %ymm0, %ymm0
    vmovupd %ymm0, 0(%rsi,%rax)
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
    vmovsd 0(%rdi), %xmm0
    vmulsd %xmm1, %xmm0, %xmm0
    vaddsd 0(%rsi), %xmm0, %xmm0
    vmovsd %xmm0, 0(%rsi)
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
    vmovupd 0(%rsi,%rax), %ymm2
    vmovupd 0(%rdi,%rax), %ymm0
    vmulpd %ymm1, %ymm0, %ymm0
    vsubpd %ymm0, %ymm2, %ymm2
    vmovupd %ymm2, 0(%rsi,%rax)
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
    vmovsd 0(%rdi), %xmm0
    vmulsd %xmm1, %xmm0, %xmm0
    vsubsd 0(%rsi), %xmm0, %xmm0
    vmovsd %xmm0, 0(%rsi)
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
    vmovupd 0(%rsi,%rax), %ymm1
    vmulpd %ymm1, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    add $32, %rax
    dec %r10
    jnz .Lvec_dot_rr2
.Lscalar_dot_rr2_start:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm0
    mov %r11, %r10
    and $3, %r10
    jz .Ldot_rr2_done
    lea (%rsi,%rax), %rsi
.Lscalar_dot_rr2:
    vmovsd 0(%rsi), %xmm1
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
    vmovupd 0(%rdi,%rax), %ymm0
    vmulpd %ymm2, %ymm0, %ymm0
    vaddpd 0(%rsi,%rax), %ymm0, %ymm0
    vmovupd %ymm0, 0(%rdi,%rax)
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
    vmovsd 0(%rdi), %xmm0
    vmulsd %xmm2, %xmm0, %xmm0
    vaddsd 0(%rsi), %xmm0, %xmm0
    vmovsd %xmm0, 0(%rdi)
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
