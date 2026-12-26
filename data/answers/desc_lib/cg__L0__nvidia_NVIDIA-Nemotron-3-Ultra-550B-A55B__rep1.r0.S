.section .rodata
.align 32
six: .double 6.0

.section .text
.globl cg
.type cg, @function

.macro APPLY u_base, v_base
    ; u_base and v_base are registers holding base pointers
    ; Uses: %rax, %rdx, %rsi, %rdi, %r10, %rcx, %rbp (nz), %rbx (stride_j), %r15 (stride_i)
    ; Stack frame slots (relative to %rsp):
    ;   0: nx, 8: ny, 16: u_i, 24: v_i, 32: u_im1_base, 40: u_ip1_base,
    ;   48: u_jm1_base, 56: u_jp1_base, 64: stride_i8, 72: stride_j8,
    ;   80: nz8_minus_32, 88: nz8, 104: i_save
    ; Constant 6.0 in %ymm15

    ; Initialize u_i, v_i
    mov \u_base, %rax
    mov %rax, 16(%rsp)       ; u_i
    mov \v_base, %rax
    mov %rax, 24(%rsp)       ; v_i

    ; Load nx
    mov 0(%rsp), %rax        ; nx -> %rax (i counter)
    test %rax, %rax
    jz 1f\@

.Li_loop\@:
    ; Load u_i, v_i for first row
    mov 16(%rsp), %rsi       ; u_row = u_i
    mov 24(%rsp), %rdi       ; v_row = v_i
    xor %r10, %r10           ; j = 0

.Lj_loop\@:
    ; Compute neighbor bases
    ; u_im1_base = (i>0) ? u_row - stride_i8 : 0
    mov 64(%rsp), %rdx       ; stride_i8
    test %rax, %rax
    jz .Lno_im1\@
    lea %rdx, -%rdx(%rsi)
    mov %rdx, 32(%rsp)
    jmp .Lafter_im1\@
.Lno_im1\@:
    movq $0, 32(%rsp)
.Lafter_im1\@:

    ; u_ip1_base = (i<nx-1) ? u_row + stride_i8 : 0
    mov 0(%rsp), %rdx        ; nx
    dec %rdx
    cmp %rax, %rdx
    jl .Lno_ip1\@
    mov 64(%rsp), %rdx
    lea %rdx, %rdx(%rsi)
    mov %rdx, 40(%rsp)
    jmp .Lafter_ip1\@
.Lno_ip1\@:
    movq $0, 40(%rsp)
.Lafter_ip1\@:

    ; u_jm1_base = (j>0) ? u_row - stride_j8 : 0
    mov 72(%rsp), %rdx       ; stride_j8
    test %r10, %r10
    jz .Lno_jm1\@
    lea %rdx, -%rdx(%rsi)
    mov %rdx, 48(%rsp)
    jmp .Lafter_jm1\@
.Lno_jm1\@:
    movq $0, 48(%rsp)
.Lafter_jm1\@:

    ; u_jp1_base = (j<ny-1) ? u_row + stride_j8 : 0
    mov 8(%rsp), %rdx        ; ny
    dec %rdx
    cmp %r10, %rdx
    jl .Lno_jp1\@
    mov 72(%rsp), %rdx
    lea %rdx, %rdx(%rsi)
    mov %rdx, 56(%rsp)
    jmp .Lafter_jp1\@
.Lno_jp1\@:
    movq $0, 56(%rsp)
.Lafter_jp1\@:

    ; Save i, load nz8_minus_32
    mov %rax, 104(%rsp)      ; save i
    mov 80(%rsp), %rax       ; nz8_minus_32
    mov $8, %rcx             ; k=1 byte offset
    cmp %rcx, %rax
    jle .Lvec_done\@

.Lvec_loop\@:
    ; v_center
    vmovupd (%rsi,%rcx), %ymm4
    ; v_left
    vmovupd -8(%rsi,%rcx), %ymm5
    ; v_right
    vmovupd 8(%rsi,%rcx), %ymm6

    ; v_im1
    mov 32(%rsp), %rdx
    test %rdx, %rdx
    jz .Lvec_no_im1\@
    vmovupd (%rdx,%rcx), %ymm7
    jmp .Lvec_after_im1\@
.Lvec_no_im1\@:
    vxorpd %ymm7, %ymm7, %ymm7
.Lvec_after_im1\@:

    ; v_ip1
    mov 40(%rsp), %rdx
    test %rdx, %rdx
    jz .Lvec_no_ip1\@
    vmovupd (%rdx,%rcx), %ymm8
    jmp .Lvec_after_ip1\@
.Lvec_no_ip1\@:
    vxorpd %ymm8, %ymm8, %ymm8
.Lvec_after_ip1\@:

    ; v_jm1
    mov 48(%rsp), %rdx
    test %rdx, %rdx
    jz .Lvec_no_jm1\@
    vmovupd (%rdx,%rcx), %ymm9
    jmp .Lvec_after_jm1\@
.Lvec_no_jm1\@:
    vxorpd %ymm9, %ymm9, %ymm9
.Lvec_after_jm1\@:

    ; v_jp1
    mov 56(%rsp), %rdx
    test %rdx, %rdx
    jz .Lvec_no_jp1\@
    vmovupd (%rdx,%rcx), %ymm10
    jmp .Lvec_after_jp1\@
.Lvec_no_jp1\@:
    vxorpd %ymm10, %ymm10, %ymm10
.Lvec_after_jp1\@:

    ; Compute 6*center - left - right - im1 - ip1 - jm1 - jp1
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
    jl .Lvec_loop\@

.Lvec_done\@:
    mov 104(%rsp), %rax      ; restore i

    ; Scalar k=0
    vmovsd (%rsi), %xmm0
    vmulsd %xmm15, %xmm0, %xmm0   ; 6*u_center (using low lane of ymm15)
    ; right neighbor if nz>1
    cmp $1, %rbp
    jle .Lno_right0\@
    vmovsd 8(%rsi), %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
.Lno_right0\@:
    ; im1
    mov 32(%rsp), %rdx
    test %rdx, %rdx
    jz .Lno_im1_s\@
    vmovsd (%rdx), %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
.Lno_im1_s\@:
    ; ip1
    mov 40(%rsp), %rdx
    test %rdx, %rdx
    jz .Lno_ip1_s\@
    vmovsd (%rdx), %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
.Lno_ip1_s\@:
    ; jm1
    mov 48(%rsp), %rdx
    test %rdx, %rdx
    jz .Lno_jm1_s\@
    vmovsd (%rdx), %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
.Lno_jm1_s\@:
    ; jp1
    mov 56(%rsp), %rdx
    test %rdx, %rdx
    jz .Lno_jp1_s\@
    vmovsd (%rdx), %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
.Lno_jp1_s\@:
    vmovsd %xmm0, (%rdi)

    ; Scalar remainder loop
    mov 88(%rsp), %rdx       ; nz8
.Lscalar_loop\@:
    cmp %rcx, %rdx
    jge .Lscalar_done\@
    vmovsd (%rsi,%rcx), %xmm0
    vmulsd %xmm15, %xmm0, %xmm0
    ; left
    test %rcx, %rcx
    jz .Lno_left_s\@
    vmovsd -8(%rsi,%rcx), %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
.Lno_left_s\@:
    ; right
    lea 8(%rcx), %r8
    cmp %r8, %rdx
    jle .Lno_right_s\@
    vmovsd 8(%rsi,%rcx), %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
.Lno_right_s\@:
    ; im1
    mov 32(%rsp), %r8
    test %r8, %r8
    jz .Lno_im1_s2\@
    vmovsd (%r8,%rcx), %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
.Lno_im1_s2\@:
    ; ip1
    mov 40(%rsp), %r8
    test %r8, %r8
    jz .Lno_ip1_s2\@
    vmovsd (%r8,%rcx), %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
.Lno_ip1_s2\@:
    ; jm1
    mov 48(%rsp), %r8
    test %r8, %r8
    jz .Lno_jm1_s2\@
    vmovsd (%r8,%rcx), %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
.Lno_jm1_s2\@:
    ; jp1
    mov 56(%rsp), %r8
    test %r8, %r8
    jz .Lno_jp1_s2\@
    vmovsd (%r8,%rcx), %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
.Lno_jp1_s2\@:
    vmovsd %xmm0, (%rdi,%rcx)
    add $8, %rcx
    jmp .Lscalar_loop\@
.Lscalar_done\@:

    ; Next row
    mov 72(%rsp), %rdx       ; stride_j8
    add %rdx, %rsi
    add %rdx, %rdi
    inc %r10
    mov 8(%rsp), %rdx        ; ny
    cmp %r10, %rdx
    jl .Lj_loop\@

    ; Next i-slice
    mov 64(%rsp), %rdx       ; stride_i8
    mov 16(%rsp), %r8
    add %rdx, %r8
    mov %r8, 16(%rsp)        ; u_i += stride_i8
    mov 24(%rsp), %r8
    add %rdx, %r8
    mov %r8, 24(%rsp)        ; v_i += stride_i8
    inc %rax
    mov 0(%rsp), %rdx        ; nx
    cmp %rax, %rdx
    jl .Li_loop\@

1\@:
.endm

cg:
    ; Prologue
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub $128, %rsp          ; stack frame

    ; Arguments: rdi=nx, rsi=ny, rdx=nz, rcx=iters, r8=b, r9=x, [rsp+184]=work
    mov 184(%rsp), %r10     ; work

    ; n = nx * ny * nz
    mov %rdi, %rax
    imul %rsi, %rax
    imul %rdx, %rax
    mov %rax, %r11          ; n

    ; r, p, q
    mov %r10, %r12          ; r = work
    lea (%r10,%r11,8), %r13 ; p = work + n
    lea (%r10,%r11,16), %r14 ; q = work + 2n

    ; strides
    mov %rsi, %rax
    imul %rdx, %rax
    mov %rax, %r15          ; stride_i = ny*nz
    mov %rdx, %rbx          ; stride_j = nz
    mov %rdx, %rbp          ; nz

    ; ny = stride_i / stride_j
    mov %r15, %rax
    xor %rdx, %rdx
    div %rbx
    mov %rax, 8(%rsp)       ; ny
    mov %rdi, 0(%rsp)       ; nx

    ; stride_i8, stride_j8, nz8, nz8_minus_32
    lea (%r15,%r15,8), %rax ; stride_i*8? Wait: stride_i is in elements. stride_i8 = stride_i * 8.
    shl $3, %rax            ; stride_i * 8
    mov %rax, 64(%rsp)      ; stride_i8
    lea (%rbx,%rbx,8), %rax
    shl $3, %rax            ; stride_j * 8 = nz * 8
    mov %rax, 72(%rsp)      ; stride_j8
    mov %rax, 88(%rsp)      ; nz8
    sub $32, %rax
    mov %rax, 80(%rsp)      ; nz8_minus_32

    ; iters slot
    mov %rcx, 96(%rsp)

    ; Load constant 6.0 into ymm15
    vbroadcastsd six(%rip), %ymm15

    ; First apply: x -> q
    APPLY %r9, %r14

    ; r = b - q
    mov %r8, %rsi           ; b
    mov %r14, %rdi          ; q
    mov %r12, %rdx          ; r
    mov %r11, %rax
    shr $2, %rax
    mov %rax, %r10
    xor %rax, %rax
.Lvec_sub:
    vmovupd (%rsi,%rax), %ymm0
    vmovupd (%rdi,%rax), %ymm1
    vsubpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rdx,%rax)
    add $32, %rax
    dec %r10
    jnz .Lvec_sub
    mov %r11, %r10
    and $3, %r10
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

    ; p = r
    mov %r12, %rsi
    mov %r13, %rdi
    mov %r11, %rax
    shr $2, %rax
    mov %rax, %r10
    xor %rax, %rax
.Lvec_copy:
    vmovupd (%rsi,%rax), %ymm0
    vmovupd %ymm0, (%rdi,%rax)
    add $32, %rax
    dec %r10
    jnz .Lvec_copy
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

    ; rr = dot(r, r)
    mov %r12, %rsi
    mov %r11, %rax
    shr $2, %rax
    mov %rax, %r10
    xor %rax, %rax
    vxorpd %ymm0, %ymm0, %ymm0
.Lvec_dot_rr:
    vmovupd (%rsi,%rax), %ymm1
    vmulpd %ymm1, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    add $32, %rax
    dec %r10
    jnz .Lvec_dot_rr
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
    ; rr in xmm0

    ; Main loop
    mov 96(%rsp), %rcx      ; iters
    test %rcx, %rcx
    jz .Lmain_done

.Lmain_loop:
    ; apply(p, q)
    APPLY %r13, %r14

    ; dot(p, q)
    mov %r13, %rsi
    mov %r14, %rdi
    mov %r11, %rax
    shr $2, %rax
    mov %rax, %r10
    xor %rax, %rax
    vxorpd %ymm1, %ymm1, %ymm1
.Lvec_dot_pq:
    vmovupd (%rsi,%rax), %ymm2
    vmovupd (%rdi,%rax), %ymm3
    vmulpd %ymm2, %ymm3, %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    add $32, %rax
    dec %r10
    jnz .Lvec_dot_pq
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
    ; dot(p,q) in xmm1
    vmovsd %xmm0, %xmm2     ; save rr
    vdivsd %xmm1, %xmm0, %xmm1   ; alpha = rr / dot(p,q)

    ; x += alpha * p
    vbroadcastsd %xmm1, %ymm1
    mov %r9, %rsi           ; x
    mov %r13, %rdi          ; p
    mov %r11, %rax
    shr $2, %rax
    mov %rax, %r10
    xor %rax, %rax
.Lvec_axpy_x:
    vmovupd (%rdi,%rax), %ymm0
    vmulpd %ymm1, %ymm0, %ymm0
    vaddpd (%rsi,%rax), %ymm0, %ymm0
    vmovupd %ymm0, (%rsi,%rax)
    add $32, %rax
    dec %r10
    jnz .Lvec_axpy_x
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

    ; r -= alpha * q
    mov %r12, %rsi          ; r
    mov %r14, %rdi          ; q
    mov %r11, %rax
    shr $2, %rax
    mov %rax, %r10
    xor %rax, %rax
.Lvec_axpy_r:
    vmovupd (%rsi,%rax), %ymm2
    vmovupd (%rdi,%rax), %ymm0
    vmulpd %ymm1, %ymm0, %ymm0
    vsubpd %ymm0, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi,%rax)
    add $32, %rax
    dec %r10
    jnz .Lvec_axpy_r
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

    ; rr_new = dot(r, r)
    mov %r12, %rsi
    mov %r11, %rax
    shr $2, %rax
    mov %rax, %r10
    xor %rax, %rax
    vxorpd %ymm0, %ymm0, %ymm0
.Lvec_dot_rr2:
    vmovupd (%rsi,%rax), %ymm1
    vmulpd %ymm1, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    add $32, %rax
    dec %r10
    jnz .Lvec_dot_rr2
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
    ; rr_new in xmm0
    vdivsd %xmm2, %xmm0, %xmm2   ; beta = rr_new / rr
    ; rr_new becomes rr (already in xmm0)

    ; p = r + beta * p
    vbroadcastsd %xmm2, %ymm2
    mov %r12, %rsi          ; r
    mov %r13, %rdi          ; p
    mov %r11, %rax
    shr $2, %rax
    mov %rax, %r10
    xor %rax, %rax
.Lvec_p_update:
    vmovupd (%rdi,%rax), %ymm0
    vmulpd %ymm2, %ymm0, %ymm0
    vaddpd (%rsi,%rax), %ymm0, %ymm0
    vmovupd %ymm0, (%rdi,%rax)
    add $32, %rax
    dec %r10
    jnz .Lvec_p_update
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
    ; Result in xmm0
    add $128, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

.size cg, .-cg
