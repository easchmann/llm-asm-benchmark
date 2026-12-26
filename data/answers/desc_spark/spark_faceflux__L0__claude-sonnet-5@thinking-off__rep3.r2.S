.text

.set G, 4

.globl spark_faceflux
.type spark_faceflux,@function

/* ============================================================= */
/* void spark_faceflux(long n, const double *q, const long *shock,
       long hybrid, double tiny, double smalldens, double smallpres,
       double cvisc, double *flux) */
spark_faceflux:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $560, %rsp

    mov %rdi, 0(%rsp)      /* n */
    mov %rsi, 8(%rsp)      /* q */
    mov %rdx, 16(%rsp)     /* shock */
    mov %rcx, 24(%rsp)     /* hybrid */
    movsd %xmm0, 32(%rsp)  /* tiny */
    movsd %xmm1, 40(%rsp)  /* smalldens */
    movsd %xmm2, 48(%rsp)  /* smallpres */
    movsd %xmm3, 56(%rsp)  /* cvisc */
    mov %r8, 64(%rsp)      /* flux */

    movq $-1, 240(%rsp)

.Lloop_c:
    mov 240(%rsp), %rax
    mov 0(%rsp), %rcx
    cmp %rcx, %rax
    jg .Lloop_c_end

    mov 8(%rsp), %rdi
    mov %rax, %rsi
    call flattening_impl
    movsd %xmm0, 248(%rsp)

    mov 8(%rsp), %rdi
    mov 240(%rsp), %rsi
    movsd 248(%rsp), %xmm0
    movsd 40(%rsp), %xmm1
    movsd 48(%rsp), %xmm2
    lea 128(%rsp), %rdx
    lea 184(%rsp), %rcx
    call reconstruct_impl

    mov 240(%rsp), %rax
    cmp $0, %rax
    jl .Lskip_flux

    mov 8(%rsp), %rdi
    mov %rax, %rsi
    dec %rsi
    add $G, %rsi
    imul $7, %rsi, %rsi
    lea (%rdi,%rsi,8), %r12

    mov %rax, %rsi
    add $G, %rsi
    imul $7, %rsi, %rsi
    lea (%rdi,%rsi,8), %r13

    mov 64(%rsp), %r14
    imul $5, %rax, %rbx
    lea (%r14,%rbx,8), %r14

    mov 24(%rsp), %rax
    xor %r15d, %r15d
    test %rax, %rax
    jz .Lno_hybrid
    mov 16(%rsp), %rbx
    mov 240(%rsp), %rax
    mov 8(%rbx,%rax,8), %rcx
    mov 16(%rbx,%rax,8), %rdx
    or %rdx, %rcx
    cmp $0, %rcx
    setne %r15b
.Lno_hybrid:

    mov %r12, 256(%rsp)
    mov %r13, 264(%rsp)
    mov %r14, 272(%rsp)
    mov %r15, 280(%rsp)

    lea 72(%rsp), %rdi
    lea 128(%rsp), %rsi
    mov %r15d, %edx
    movsd 32(%rsp), %xmm0
    mov 272(%rsp), %rcx
    call riemann_impl

    mov 256(%rsp), %r12
    mov 264(%rsp), %r13
    mov 272(%rsp), %r14

    movsd 8(%r13), %xmm1
    movsd 8(%r12), %xmm2
    subsd %xmm2, %xmm1
    xorpd %xmm3, %xmm3
    subsd %xmm1, %xmm3
    xorpd %xmm4, %xmm4
    maxsd %xmm4, %xmm3
    movsd 56(%rsp), %xmm5
    mulsd %xmm3, %xmm5
    movsd %xmm5, 288(%rsp)

    movsd 8(%r12), %xmm0
    mulsd %xmm0, %xmm0
    movsd 16(%r12), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 24(%r12), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mov $0x3FE0000000000000, %rax
    movq %rax, %xmm1
    mulsd %xmm1, %xmm0
    movsd 0(%r12), %xmm1
    mulsd %xmm1, %xmm0
    addsd 48(%r12), %xmm0
    movsd %xmm0, 296(%rsp)

    movsd 8(%r13), %xmm0
    mulsd %xmm0, %xmm0
    movsd 16(%r13), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 24(%r13), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mov $0x3FE0000000000000, %rax
    movq %rax, %xmm1
    mulsd %xmm1, %xmm0
    movsd 0(%r13), %xmm1
    mulsd %xmm1, %xmm0
    addsd 48(%r13), %xmm0
    movsd %xmm0, 304(%rsp)

    movsd 288(%rsp), %xmm5

    movsd 0(%r12), %xmm0
    subsd 0(%r13), %xmm0
    mulsd %xmm5, %xmm0
    movsd 0(%r14), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, 0(%r14)

    movsd 0(%r12), %xmm0
    mulsd 8(%r12), %xmm0
    movsd 0(%r13), %xmm1
    mulsd 8(%r13), %xmm1
    subsd %xmm1, %xmm0
    mulsd %xmm5, %xmm0
    movsd 8(%r14), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, 8(%r14)

    movsd 0(%r12), %xmm0
    mulsd 16(%r12), %xmm0
    movsd 0(%r13), %xmm1
    mulsd 16(%r13), %xmm1
    subsd %xmm1, %xmm0
    mulsd %xmm5, %xmm0
    movsd 16(%r14), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, 16(%r14)

    movsd 0(%r12), %xmm0
    mulsd 24(%r12), %xmm0
    movsd 0(%r13), %xmm1
    mulsd 24(%r13), %xmm1
    subsd %xmm1, %xmm0
    mulsd %xmm5, %xmm0
    movsd 24(%r14), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, 24(%r14)

    movsd 296(%rsp), %xmm0
    subsd 304(%rsp), %xmm0
    mulsd %xmm5, %xmm0
    movsd 32(%r14), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, 32(%r14)

.Lskip_flux:
    lea 184(%rsp), %rsi
    lea 72(%rsp), %rdi
    mov $7, %rcx
.Lcopy_loop:
    movsd (%rsi), %xmm0
    movsd %xmm0, (%rdi)
    add $8, %rsi
    add $8, %rdi
    dec %rcx
    jnz .Lcopy_loop

    mov 240(%rsp), %rax
    inc %rax
    mov %rax, 240(%rsp)
    jmp .Lloop_c

.Lloop_c_end:
    add $560, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

/* ============================================================= */
flattening_impl:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $64, %rsp

    mov %rdi, 0(%rsp)
    mov %rsi, 8(%rsp)

    mov $0x3FF0000000000000, %rax
    movq %rax, %xmm0
    movsd %xmm0, 16(%rsp)

    mov %rsi, %rax
    dec %rax
    mov %rax, 24(%rsp)

.Lflat_loop:
    mov 24(%rsp), %rax
    mov 8(%rsp), %rcx
    inc %rcx
    cmp %rcx, %rax
    jg .Lflat_done

    mov 0(%rsp), %rdi
    mov %rax, %rsi

    mov %rsi, %rdx
    inc %rdx
    add $G, %rdx
    imul $7, %rdx, %rdx
    add $4, %rdx
    movsd (%rdi,%rdx,8), %xmm0
    mov %rsi, %rdx
    dec %rdx
    add $G, %rdx
    imul $7, %rdx, %rdx
    add $4, %rdx
    movsd (%rdi,%rdx,8), %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, 32(%rsp)

    mov %rsi, %rdx
    add $2, %rdx
    add $G, %rdx
    imul $7, %rdx, %rdx
    add $4, %rdx
    movsd (%rdi,%rdx,8), %xmm0
    mov %rsi, %rdx
    sub $2, %rdx
    add $G, %rdx
    imul $7, %rdx, %rdx
    add $4, %rdx
    movsd (%rdi,%rdx,8), %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, 40(%rsp)

    movsd 32(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    subsd %xmm0, %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, 32(%rsp)

    movsd 40(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    subsd %xmm0, %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, 40(%rsp)

    mov $0x2A247BC7B454B10F, %rax
    movq %rax, %xmm2
    movsd 40(%rsp), %xmm1
    maxsd %xmm2, %xmm1
    movsd 32(%rsp), %xmm0
    divsd %xmm1, %xmm0
    movsd %xmm0, 48(%rsp)

    mov %rsi, %rdx
    add $G, %rdx
    imul $7, %rdx, %rdx
    movsd 40(%rdi,%rdx,8), %xmm1
    movsd 32(%rdi,%rdx,8), %xmm2
    mulsd %xmm2, %xmm1
    movsd 32(%rsp), %xmm0
    divsd %xmm1, %xmm0
    movsd %xmm0, 56(%rsp)

    mov $0x3FEB333333333333, %rax
    movq %rax, %xmm1
    movsd 48(%rsp), %xmm0
    movsd %xmm1, %xmm2
    subsd %xmm0, %xmm2
    mov $0x3FB999999999999A, %rax
    movq %rax, %xmm3
    divsd %xmm3, %xmm2
    mov $0x3FF0000000000000, %rax
    movq %rax, %xmm4
    minsd %xmm4, %xmm2
    xorpd %xmm4, %xmm4
    maxsd %xmm4, %xmm2

    mov %rsi, %rdx
    inc %rdx
    add $G, %rdx
    imul $7, %rdx, %rdx
    movsd 8(%rdi,%rdx,8), %xmm5
    mov %rsi, %rdx
    dec %rdx
    add $G, %rdx
    imul $7, %rdx, %rdx
    movsd 8(%rdi,%rdx,8), %xmm6
    comisd %xmm6, %xmm5
    jnb .Lflat_else

    mov $0x3FE8000000000000, %rax
    movq %rax, %xmm1
    movsd 56(%rsp), %xmm0
    movsd %xmm1, %xmm3
    subsd %xmm0, %xmm3
    mov $0x3FE0000000000000, %rax
    movq %rax, %xmm4
    divsd %xmm4, %xmm3
    mov $0x3FF0000000000000, %rax
    movq %rax, %xmm4
    minsd %xmm4, %xmm3
    xorpd %xmm4, %xmm4
    maxsd %xmm4, %xmm3
    maxsd %xmm3, %xmm2
    jmp .Lflat_fset
.Lflat_else:
    mov $0x3FF0000000000000, %rax
    movq %rax, %xmm2
.Lflat_fset:
    movsd 16(%rsp), %xmm0
    minsd %xmm2, %xmm0
    movsd %xmm0, 16(%rsp)

    mov 24(%rsp), %rax
    inc %rax
    mov %rax, 24(%rsp)
    jmp .Lflat_loop

.Lflat_done:
    movsd 16(%rsp), %xmm0
    add $64, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

/* ============================================================= */
reconstruct_impl:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $112, %rsp

    mov %rdi, 0(%rsp)
    mov %rsi, 8(%rsp)
    movsd %xmm0, 16(%rsp)
    movsd %xmm1, 24(%rsp)
    movsd %xmm2, 32(%rsp)
    mov %rdx, 40(%rsp)
    mov %rcx, 48(%rsp)
    movq $0, 56(%rsp)

.Lrec_loop:
    mov 56(%rsp), %rax
    cmp $7, %rax
    jge .Lrec_done

    mov 0(%rsp), %rdi
    mov 8(%rsp), %rsi
    mov %rax, %rcx

    mov %rsi, %rdx
    sub $2, %rdx
    add $G, %rdx
    imul $7, %rdx, %rdx
    add %rcx, %rdx
    movsd (%rdi,%rdx,8), %xmm0
    movsd %xmm0, 64(%rsp)

    mov %rsi, %rdx
    dec %rdx
    add $G, %rdx
    imul $7, %rdx, %rdx
    add %rcx, %rdx
    movsd (%rdi,%rdx,8), %xmm0
    movsd %xmm0, 72(%rsp)

    mov %rsi, %rdx
    add $G, %rdx
    imul $7, %rdx, %rdx
    add %rcx, %rdx
    movsd (%rdi,%rdx,8), %xmm0
    movsd %xmm0, 80(%rsp)

    mov %rsi, %rdx
    inc %rdx
    add $G, %rdx
    imul $7, %rdx, %rdx
    add %rcx, %rdx
    movsd (%rdi,%rdx,8), %xmm0
    movsd %xmm0, 88(%rsp)

    mov %rsi, %rdx
    add $2, %rdx
    add $G, %rdx
    imul $7, %rdx, %rdx
    add %rcx, %rdx
    movsd (%rdi,%rdx,8), %xmm0
    movsd %xmm0, 96(%rsp)

    movsd 64(%rsp), %xmm10
    movsd 72(%rsp), %xmm11
    movsd 80(%rsp), %xmm12
    movsd 88(%rsp), %xmm13
    movsd 96(%rsp), %xmm14

    mov $0x4000000000000000, %rax
    movq %rax, %xmm1
    movsd %xmm11, %xmm0
    mulsd %xmm1, %xmm0
    movsd %xmm10, %xmm2
    subsd %xmm0, %xmm2
    addsd %xmm12, %xmm2
    movsd %xmm2, %xmm3
    mulsd %xmm2, %xmm3

    mov $0x4010000000000000, %rax
    movq %rax, %xmm4
    movsd %xmm11, %xmm0
    mulsd %xmm4, %xmm0
    movsd %xmm10, %xmm5
    subsd %xmm0, %xmm5
    mov $0x4008000000000000, %rax
    movq %rax, %xmm4
    movsd %xmm12, %xmm0
    mulsd %xmm4, %xmm0
    addsd %xmm0, %xmm5
    movsd %xmm5, %xmm4
    mulsd %xmm5, %xmm4

    mov $0x3FF5555555555555, %rax
    movq %rax, %xmm6
    mulsd %xmm6, %xmm3
    mov $0x3FD0000000000000, %rax
    movq %rax, %xmm6
    mulsd %xmm6, %xmm4
    addsd %xmm4, %xmm3
    movsd %xmm3, %xmm7

    mov $0x4000000000000000, %rax
    movq %rax, %xmm1
    movsd %xmm12, %xmm0
    mulsd %xmm1, %xmm0
    movsd %xmm11, %xmm2
    subsd %xmm0, %xmm2
    addsd %xmm13, %xmm2
    movsd %xmm2, %xmm3
    mulsd %xmm2, %xmm3

    movsd %xmm11, %xmm5
    subsd %xmm13, %xmm5
    movsd %xmm5, %xmm4
    mulsd %xmm5, %xmm4

    mov $0x3FF5555555555555, %rax
    movq %rax, %xmm6
    mulsd %xmm6, %xmm3
    mov $0x3FD0000000000000, %rax
    movq %rax, %xmm6
    mulsd %xmm6, %xmm4
    addsd %xmm4, %xmm3
    movsd %xmm3, %xmm8

    mov $0x4000000000000000, %rax
    movq %rax, %xmm1
    movsd %xmm13, %xmm0
    mulsd %xmm1, %xmm0
    movsd %xmm12, %xmm2
    subsd %xmm0, %xmm2
    addsd %xmm14, %xmm2
    movsd %xmm2, %xmm3
    mulsd %xmm2, %xmm3

    mov $0x4008000000000000, %rax
    movq %rax, %xmm4
    movsd %xmm12, %xmm0
    mulsd %xmm4, %xmm0
    mov $0x4010000000000000, %rax
    movq %rax, %xmm4
    movsd %xmm13, %xmm5
    mulsd %xmm4, %xmm5
    subsd %xmm5, %xmm0
    addsd %xmm14, %xmm0
    movsd %xmm0, %xmm4
    mulsd %xmm0, %xmm4

    mov $0x3FF5555555555555, %rax
    movq %rax, %xmm6
    mulsd %xmm6, %xmm3
    mov $0x3FD0000000000000, %rax
    movq %rax, %xmm6
    mulsd %xmm6, %xmm4
    addsd %xmm4, %xmm3
    movsd %xmm3, %xmm9

    movsd %xmm7, %xmm0
    subsd %xmm9, %xmm0
    xorpd %xmm1, %xmm1
    subsd %xmm0, %xmm1
    maxsd %xmm1, %xmm0

    mov $0x3FF0000000000000, %rax
    movq %rax, %xmm2
    mov $0x3850A1F5C2EDC5E0, %rax
    movq %rax, %xmm3
    movsd %xmm7, %xmm4
    addsd %xmm3, %xmm4
    movsd %xmm0, %xmm5
    divsd %xmm4, %xmm5
    addsd %xmm2, %xmm5
    movsd %xmm5, %xmm7

    movsd %xmm8, %xmm4
    addsd %xmm3, %xmm4
    movsd %xmm0, %xmm5
    divsd %xmm4, %xmm5
    addsd %xmm2, %xmm5
    movsd %xmm5, %xmm8

    movsd %xmm9, %xmm4
    addsd %xmm3, %xmm4
    movsd %xmm0, %xmm5
    divsd %xmm4, %xmm5
    addsd %xmm2, %xmm5
    movsd %xmm5, %xmm9

    mov $0x3FB999999999999A, %rax
    movq %rax, %xmm1
    movsd %xmm7, %xmm0
    mulsd %xmm1, %xmm0
    mov $0x3FE3333333333333, %rax
    movq %rax, %xmm1
    movsd %xmm8, %xmm2
    mulsd %xmm1, %xmm2
    mov $0x3FD3333333333333, %rax
    movq %rax, %xmm1
    movsd %xmm9, %xmm3
    mulsd %xmm1, %xmm3

    movsd %xmm0, %xmm4
    addsd %xmm2, %xmm4
    addsd %xmm3, %xmm4
    mov $0x3FF0000000000000, %rax
    movq %rax, %xmm5
    divsd %xmm4, %xmm5

    movsd %xmm10, %xmm6
    mov $0x3FD5555555555555, %rax
    movq %rax, %xmm1
    mulsd %xmm1, %xmm6
    movsd %xmm11, %xmm15
    mov $0xBFE2AAAAAAAAAAAB, %rax
    movq %rax, %xmm1
    mulsd %xmm1, %xmm15
    addsd %xmm15, %xmm6
    movsd %xmm12, %xmm15
    mov $0x3FFD555555555555, %rax
    movq %rax, %xmm1
    mulsd %xmm1, %xmm15
    addsd %xmm15, %xmm6
    mulsd %xmm0, %xmm6
    mulsd %xmm5, %xmm6

    movsd %xmm11, %xmm15
    mov $0xBFC5555555555555, %rax
    movq %rax, %xmm1
    mulsd %xmm1, %xmm15
    movsd %xmm12, %xmm1
    mov $0x3FEAAAAAAAAAAAAB, %rax
    movq %rax, %xmm0
    mulsd %xmm0, %xmm1
    addsd %xmm1, %xmm15
    movsd %xmm13, %xmm1
    mov $0x3FD5555555555555, %rax
    movq %rax, %xmm0
    mulsd %xmm0, %xmm1
    addsd %xmm1, %xmm15
    mulsd %xmm2, %xmm15
    mulsd %xmm5, %xmm15
    addsd %xmm15, %xmm6

    movsd %xmm12, %xmm15
    mov $0x3FD5555555555555, %rax
    movq %rax, %xmm1
    mulsd %xmm1, %xmm15
    movsd %xmm13, %xmm1
    mov $0x3FEAAAAAAAAAAAAB, %rax
    movq %rax, %xmm0
    mulsd %xmm0, %xmm1
    addsd %xmm1, %xmm15
    movsd %xmm14, %xmm1
    mov $0xBFC5555555555555, %rax
    movq %rax, %xmm0
    mulsd %xmm0, %xmm1
    addsd %xmm1, %xmm15
    mulsd %xmm3, %xmm15
    mulsd %xmm5, %xmm15
    addsd %xmm15, %xmm6

    movsd 16(%rsp), %xmm1
    movsd %xmm6, %xmm2
    mulsd %xmm1, %xmm2
    mov $0x3FF0000000000000, %rax
    movq %rax, %xmm3
    subsd %xmm1, %xmm3
    movsd %xmm12, %xmm4
    mulsd %xmm3, %xmm4
    addsd %xmm4, %xmm2
    movsd %xmm2, 104(%rsp)

    mov $0x3FD3333333333333, %rax
    movq %rax, %xmm1
    movsd %xmm7, %xmm0
    mulsd %xmm1, %xmm0
    mov $0x3FE3333333333333, %rax
    movq %rax, %xmm1
    movsd %xmm8, %xmm2
    mulsd %xmm1, %xmm2
    mov $0x3FB999999999999A, %rax
    movq %rax, %xmm1
    movsd %xmm9, %xmm3
    mulsd %xmm1, %xmm3

    movsd %xmm0, %xmm4
    addsd %xmm2, %xmm4
    addsd %xmm3, %xmm4
    mov $0x3FF0000000000000, %rax
    movq %rax, %xmm5
    divsd %xmm4, %xmm5

    movsd %xmm10, %xmm6
    mov $0xBFC5555555555555, %rax
    movq %rax, %xmm1
    mulsd %xmm1, %xmm6
    movsd %xmm11, %xmm15
    mov $0x3FEAAAAAAAAAAAAB, %rax
    movq %rax, %xmm1
    mulsd %xmm1, %xmm15
    addsd %xmm15, %xmm6
    movsd %xmm12, %xmm15
    mov $0x3FD5555555555555, %rax
    movq %rax, %xmm1
    mulsd %xmm1, %xmm15
    addsd %xmm15, %xmm6
    mulsd %xmm0, %xmm6
    mulsd %xmm5, %xmm6

    movsd %xmm11, %xmm15
    mov $0x3FD5555555555555, %rax
    movq %rax, %xmm1
    mulsd %xmm1, %xmm15
    movsd %xmm12, %xmm1
    mov $0x3FEAAAAAAAAAAAAB, %rax
    movq %rax, %xmm0
    mulsd %xmm0, %xmm1
    addsd %xmm1, %xmm15
    movsd %xmm13, %xmm1
    mov $0xBFC5555555555555, %rax
    movq %rax, %xmm0
    mulsd %xmm0, %xmm1
    addsd %xmm1, %xmm15
    mulsd %xmm2, %xmm15
    mulsd %xmm5, %xmm15
    addsd %xmm15, %xmm6

    movsd %xmm12, %xmm15
    mov $0x3FFD555555555555, %rax
    movq %rax, %xmm1
    mulsd %xmm1, %xmm15
    movsd %xmm13, %xmm1
    mov $0xBFE2AAAAAAAAAAAB, %rax
    movq %rax, %xmm0
    mulsd %xmm0, %xmm1
    addsd %xmm1, %xmm15
    movsd %xmm14, %xmm1
    mov $0x3FD5555555555555, %rax
    movq %rax, %xmm0
    mulsd %xmm0, %xmm1
    addsd %xmm1, %xmm15
    mulsd %xmm3, %xmm15
    mulsd %xmm5, %xmm15
    addsd %xmm15, %xmm6

    movsd 16(%rsp), %xmm1
    movsd %xmm6, %xmm2
    mulsd %xmm1, %xmm2
    mov $0x3FF0000000000000, %rax
    movq %rax, %xmm3
    subsd %xmm1, %xmm3
    movsd %xmm12, %xmm4
    mulsd %xmm3, %xmm4
    addsd %xmm4, %xmm2

    movsd 104(%rsp), %xmm0
    movsd %xmm0, %xmm1
    subsd %xmm12, %xmm1
    movsd %xmm12, %xmm3
    subsd %xmm2, %xmm3
    mulsd %xmm3, %xmm1
    xorpd %xmm4, %xmm4
    comisd %xmm4, %xmm1
    ja .Lrec_keep

    movsd %xmm12, %xmm0
    movsd %xmm12, %xmm2

.Lrec_keep:
    mov 48(%rsp), %rdi
    mov 56(%rsp), %rsi
    movsd %xmm0, (%rdi,%rsi,8)
    mov 40(%rsp), %rdi
    movsd %xmm2, (%rdi,%rsi,8)

    mov 56(%rsp), %rax
    inc %rax
    mov %rax, 56(%rsp)
    jmp .Lrec_loop

.Lrec_done:
    mov 48(%rsp), %rdi
    movsd 0(%rdi), %xmm0
    movsd 24(%rsp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, 0(%rdi)
    movsd 32(%rdi), %xmm0
    movsd 32(%rsp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, 32(%rdi)

    mov 40(%rsp), %rdi
    movsd 0(%rdi), %xmm0
    movsd 24(%rsp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, 0(%rdi)
    movsd 32(%rdi), %xmm0
    movsd 32(%rsp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, 32(%rdi)

    add $112, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

/* ============================================================= */
riemann_impl:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $320, %rsp

    mov %rdi, 0(%rsp)
    mov %rsi, 8(%rsp)
    mov %rdx, 16(%rsp)
    movsd %xmm0, 24(%rsp)
    mov %rcx, 32(%rsp)

    movsd 0(%rdi), %xmm0
    movsd %xmm0, 40(%rsp)
    movsd 8(%rdi), %xmm0
    movsd %xmm0, 48(%rsp)
    movsd 32(%rdi), %xmm0
    movsd %xmm0, 56(%rsp)
    movsd 0(%rsi), %xmm0
    movsd %xmm0, 64(%rsp)
    movsd 8(%rsi), %xmm0
    movsd %xmm0, 72(%rsp)
    movsd 32(%rsi), %xmm0
    movsd %xmm0, 80(%rsp)

    xorpd %xmm5, %xmm5
    movsd 24(%rsp), %xmm6

    movsd 40(%rsp), %xmm0
    comisd %xmm6, %xmm0
    jae .Lchk2
    comisd %xmm5, %xmm0
    jbe .Lchk2
    jmp .Lzero_flux
.Lchk2:
    movsd 64(%rsp), %xmm0
    comisd %xmm6, %xmm0
    jae .Lchk3
    comisd %xmm5, %xmm0
    jbe .Lchk3
    jmp .Lzero_flux
.Lchk3:
    movsd 56(%rsp), %xmm0
    comisd %xmm6, %xmm0
    jae .Lchk4
    comisd %xmm5, %xmm0
    jbe .Lchk4
    jmp .Lzero_flux
.Lchk4:
    movsd 80(%rsp), %xmm0
    comisd %xmm6, %xmm0
    jae .Lno_zero
    comisd %xmm5, %xmm0
    jbe .Lno_zero
    jmp .Lzero_flux
.Lno_zero:
    jmp .Lcontinue_riemann

.Lzero_flux:
    mov 32(%rsp), %rdi
    xorpd %xmm0, %xmm0
    movsd %xmm0, 0(%rdi)
    movsd %xmm0, 8(%rdi)
    movsd %xmm0, 16(%rdi)
    movsd %xmm0, 24(%rdi)
    movsd %xmm0, 32(%rdi)
    jmp .Lriemann_ret

.Lcontinue_riemann:
    mov 0(%rsp), %rdi
    movsd 40(%rdi), %xmm0
    mulsd 56(%rsp), %xmm0
    movsd 40(%rsp), %xmm1
    divsd %xmm1, %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, 88(%rsp)

    mov 8(%rsp), %rsi
    movsd 40(%rsi), %xmm0
    mulsd 80(%rsp), %xmm0
    movsd 64(%rsp), %xmm1
    divsd %xmm1, %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, 96(%rsp)

    movsd 48(%rsp), %xmm0
    subsd 88(%rsp), %xmm0
    movsd 72(%rsp), %xmm1
    subsd 96(%rsp), %xmm1
    minsd %xmm1, %xmm0
    movsd %xmm0, 104(%rsp)

    movsd 48(%rsp), %xmm0
    addsd 88(%rsp), %xmm0
    movsd 72(%rsp), %xmm1
    addsd 96(%rsp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, 112(%rsp)

    mov 0(%rsp), %rdi
    movsd 8(%rdi), %xmm0
    mulsd %xmm0, %xmm0
    movsd 16(%rdi), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 24(%rdi), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, %xmm2

    mov 8(%rsp), %rsi
    movsd 8(%rsi), %xmm0
    mulsd %xmm0, %xmm0
    movsd 16(%rsi), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 24(%rsi), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, %xmm3

    mov 0(%rsp), %rdi
    movsd 40(%rsp), %xmm0
    movsd %xmm0, 120(%rsp)
    movsd %xmm0, %xmm1
    mulsd 8(%rdi), %xmm1
    movsd %xmm1, 128(%rsp)
    movsd %xmm0, %xmm1
    mulsd 16(%rdi), %xmm1
    movsd %xmm1, 136(%rsp)
    movsd %xmm0, %xmm1
    mulsd 24(%rdi), %xmm1
    movsd %xmm1, 144(%rsp)
    mov $0x3FE0000000000000, %rax
    movq %rax, %xmm4
    mulsd %xmm2, %xmm4
    mulsd %xmm0, %xmm4
    addsd 48(%rdi), %xmm4
    movsd %xmm4, 152(%rsp)

    mov 8(%rsp), %rsi
    movsd 64(%rsp), %xmm0
    movsd %xmm0, 160(%rsp)
    movsd %xmm0, %xmm1
    mulsd 8(%rsi), %xmm1
    movsd %xmm1, 168(%rsp)
    movsd %xmm0, %xmm1
    mulsd 16(%rsi), %xmm1
    movsd %xmm1, 176(%rsp)
    movsd %xmm0, %xmm1
    mulsd 24(%rsi), %xmm1
    movsd %xmm1, 184(%rsp)
    mov $0x3FE0000000000000, %rax
    movq %rax, %xmm4
    mulsd %xmm3, %xmm4
    mulsd %xmm0, %xmm4
    addsd 48(%rsi), %xmm4
    movsd %xmm4, 192(%rsp)

    mov 0(%rsp), %rdi
    movsd 40(%rsp), %xmm0
    mulsd 48(%rsp), %xmm0
    movsd %xmm0, 200(%rsp)
    movsd %xmm0, %xmm1
    mulsd 48(%rsp), %xmm1
    addsd 56(%rsp), %xmm1
    movsd %xmm1, 208(%rsp)
    movsd %xmm0, %xmm1
    mulsd 16(%rdi), %xmm1
    movsd %xmm1, 216(%rsp)
    movsd %xmm0, %xmm1
    mulsd 24(%rdi), %xmm1
    movsd %xmm1, 224(%rsp)
    movsd 152(%rsp), %xmm1
    addsd 56(%rsp), %xmm1
    mulsd 48(%rsp), %xmm1
    movsd %xmm1, 232(%rsp)

    mov 8(%rsp), %rsi
    movsd 64(%rsp), %xmm0
    mulsd 72(%rsp), %xmm0
    movsd %xmm0, 240(%rsp)
    movsd %xmm0, %xmm1
    mulsd 72(%rsp), %xmm1
    addsd 80(%rsp), %xmm1
    movsd %xmm1, 248(%rsp)
    movsd %xmm0, %xmm1
    mulsd 16(%rsi), %xmm1
    movsd %xmm1, 256(%rsp)
    movsd %xmm0, %xmm1
    mulsd 24(%rsi), %xmm1
    movsd %xmm1, 264(%rsp)
    movsd 192(%rsp), %xmm1
    addsd 80(%rsp), %xmm1
    mulsd 72(%rsp), %xmm1
    movsd %xmm1, 272(%rsp)

    mov 16(%rsp), %rax
    test %rax, %rax
    jz .Lnot_hll

    movsd 104(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jbe .Lhll_chk_SR
    mov 32(%rsp), %rdi
    movsd 200(%rsp), %xmm0
    movsd %xmm0, 0(%rdi)
    movsd 208(%rsp), %xmm0
    movsd %xmm0, 8(%rdi)
    movsd 216(%rsp), %xmm0
    movsd %xmm0, 16(%rdi)
    movsd 224(%rsp), %xmm0
    movsd %xmm0, 24(%rdi)
    movsd 232(%rsp), %xmm0
    movsd %xmm0, 32(%rdi)
    jmp .Lriemann_ret
.Lhll_chk_SR:
    movsd 112(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jae .Lhll_mid
    mov 32(%rsp), %rdi
    movsd 240(%rsp), %xmm0
    movsd %xmm0, 0(%rdi)
    movsd 248(%rsp), %xmm0
    movsd %xmm0, 8(%rdi)
    movsd 256(%rsp), %xmm0
    movsd %xmm0, 16(%rdi)
    movsd 264(%rsp), %xmm0
    movsd %xmm0, 24(%rdi)
    movsd 272(%rsp), %xmm0
    movsd %xmm0, 32(%rdi)
    jmp .Lriemann_ret
.Lhll_mid:
    mov 32(%rsp), %rdi
    movsd 112(%rsp), %xmm7
    movsd 104(%rsp), %xmm8
    movsd %xmm7, %xmm9
    subsd %xmm8, %xmm9
    mov $0, %rcx
.Lhll_loop:
    cmp $5, %rcx
    jge .Lriemann_ret
    movsd 200(%rsp,%rcx,8), %xmm0
    mulsd %xmm7, %xmm0
    movsd 240(%rsp,%rcx,8), %xmm1
    mulsd %xmm8, %xmm1
    subsd %xmm1, %xmm0
    movsd 160(%rsp,%rcx,8), %xmm2
    subsd 120(%rsp,%rcx,8), %xmm2
    movsd %xmm7, %xmm3
    mulsd %xmm8, %xmm3
    mulsd %xmm2, %xmm3
    addsd %xmm3, %xmm0
    divsd %xmm9, %xmm0
    movsd %xmm0, (%rdi,%rcx,8)
    inc %rcx
    jmp .Lhll_loop

.Lnot_hll:
    movsd 104(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jb .Lexact_notSL
    mov 32(%rsp), %rdi
    movsd 200(%rsp), %xmm0
    movsd %xmm0, 0(%rdi)
    movsd 208(%rsp), %xmm0
    movsd %xmm0, 8(%rdi)
    movsd 216(%rsp), %xmm0
    movsd %xmm0, 16(%rdi)
    movsd 224(%rsp), %xmm0
    movsd %xmm0, 24(%rdi)
    movsd 232(%rsp), %xmm0
    movsd %xmm0, 32(%rdi)
    jmp .Lriemann_ret

.Lexact_notSL:
    movsd 64(%rsp), %xmm0
    mulsd 72(%rsp), %xmm0
    movsd 112(%rsp), %xmm1
    subsd 72(%rsp), %xmm1
    movsd %xmm1, 288(%rsp)
    mulsd %xmm1, %xmm0

    movsd 40(%rsp), %xmm2
    mulsd 48(%rsp), %xmm2
    movsd 104(%rsp), %xmm3
    subsd 48(%rsp), %xmm3
    movsd %xmm3, 296(%rsp)
    mulsd %xmm3, %xmm2

    subsd %xmm2, %xmm0
    movsd 56(%rsp), %xmm4
    addsd %xmm4, %xmm0
    movsd 80(%rsp), %xmm4
    subsd %xmm4, %xmm0

    movsd 64(%rsp), %xmm5
    mulsd 288(%rsp), %xmm5
    movsd 40(%rsp), %xmm6
    mulsd 296(%rsp), %xmm6
    subsd %xmm6, %xmm5
    divsd %xmm5, %xmm0
    movsd %xmm0, 280(%rsp)

    movsd 296(%rsp), %xmm1
    movsd %xmm1, 288(%rsp)
    movsd 104(%rsp), %xmm2
    subsd %xmm0, %xmm2
    movsd %xmm2, 296(%rsp)

    movsd 112(%rsp), %xmm3
    subsd 72(%rsp), %xmm3
    movsd %xmm3, 304(%rsp)
    movsd 112(%rsp), %xmm4
    subsd %xmm0, %xmm4
    movsd %xmm4, 312(%rsp)

    movsd 280(%rsp), %xmm5
    subsd 48(%rsp), %xmm5
    movsd 40(%rsp), %xmm6
    mulsd 288(%rsp), %xmm6
    mulsd %xmm5, %xmm6
    addsd 56(%rsp), %xmm6
    movsd %xmm6, 40(%rsp)

    movsd 280(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jb .Lexact_qs_neg

    movsd 120(%rsp), %xmm2
    movsd 288(%rsp), %xmm3
    movsd 296(%rsp), %xmm4
    mulsd %xmm3, %xmm2
    divsd %xmm4, %xmm2
    movsd %xmm2, %xmm12

    movsd %xmm2, %xmm5
    mulsd 280(%rsp), %xmm5
    movsd %xmm5, %xmm13

    movsd 136(%rsp), %xmm6
    mulsd %xmm3, %xmm6
    divsd %xmm4, %xmm6
    movsd %xmm6, %xmm14

    movsd 144(%rsp), %xmm7
    mulsd %xmm3, %xmm7
    divsd %xmm4, %xmm7
    movsd %xmm7, %xmm15

    movsd 152(%rsp), %xmm8
    mulsd %xmm3, %xmm8
    divsd %xmm4, %xmm8
    movsd 40(%rsp), %xmm9
    mulsd 280(%rsp), %xmm9

    movsd 56(%rsp), %xmm11
    mulsd 48(%rsp), %xmm11
    subsd %xmm11, %xmm9
    divsd %xmm4, %xmm9
    addsd %xmm9, %xmm8
    movsd %xmm8, %xmm11

    movsd 104(%rsp), %xmm0
    mov 32(%rsp), %rdi

    movsd %xmm12, %xmm1
    subsd 120(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    addsd 200(%rsp), %xmm1
    movsd %xmm1, 0(%rdi)

    movsd %xmm13, %xmm1
    subsd 128(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    addsd 208(%rsp), %xmm1
    movsd %xmm1, 8(%rdi)

    movsd %xmm14, %xmm1
    subsd 136(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    addsd 216(%rsp), %xmm1
    movsd %xmm1, 16(%rdi)

    movsd %xmm15, %xmm1
    subsd 144(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    addsd 224(%rsp), %xmm1
    movsd %xmm1, 24(%rdi)

    movsd %xmm11, %xmm1
    subsd 152(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    addsd 232(%rsp), %xmm1
    movsd %xmm1, 32(%rdi)

    jmp .Lriemann_ret

.Lexact_qs_neg:
    movsd 112(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jb .Lexact_use_FR

    movsd 160(%rsp), %xmm2
    movsd 304(%rsp), %xmm3
    movsd 312(%rsp), %xmm4
    mulsd %xmm3, %xmm2
    divsd %xmm4, %xmm2
    movsd %xmm2, %xmm12

    movsd %xmm2, %xmm5
    mulsd 280(%rsp), %xmm5
    movsd %xmm5, %xmm13

    movsd 176(%rsp), %xmm6
    mulsd %xmm3, %xmm6
    divsd %xmm4, %xmm6
    movsd %xmm6, %xmm14

    movsd 184(%rsp), %xmm7
    mulsd %xmm3, %xmm7
    divsd %xmm4, %xmm7
    movsd %xmm7, %xmm15

    movsd 192(%rsp), %xmm8
    mulsd %xmm3, %xmm8
    divsd %xmm4, %xmm8
    movsd 40(%rsp), %xmm9
    mulsd 280(%rsp), %xmm9
    movsd 80(%rsp), %xmm11
    mulsd 72(%rsp), %xmm11
    subsd %xmm11, %xmm9
    divsd %xmm4, %xmm9
    addsd %xmm9, %xmm8
    movsd %xmm8, %xmm11

    movsd 112(%rsp), %xmm0
    mov 32(%rsp), %rdi

    movsd %xmm12, %xmm1
    subsd 160(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    addsd 240(%rsp), %xmm1
    movsd %xmm1, 0(%rdi)

    movsd %xmm13, %xmm1
    subsd 168(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    addsd 248(%rsp), %xmm1
    movsd %xmm1, 8(%rdi)

    movsd %xmm14, %xmm1
    subsd 176(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    addsd 256(%rsp), %xmm1
    movsd %xmm1, 16(%rdi)

    movsd %xmm15, %xmm1
    subsd 184(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    addsd 264(%rsp), %xmm1
    movsd %xmm1, 24(%rdi)

    movsd %xmm11, %xmm1
    subsd 192(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    addsd 272(%rsp), %xmm1
    movsd %xmm1, 32(%rdi)

    jmp .Lriemann_ret

.Lexact_use_FR:
    mov 32(%rsp), %rdi
    movsd 240(%rsp), %xmm0
    movsd %xmm0, 0(%rdi)
    movsd 248(%rsp), %xmm0
    movsd %xmm0, 8(%rdi)
    movsd 256(%rsp), %xmm0
    movsd %xmm0, 16(%rdi)
    movsd 264(%rsp), %xmm0
    movsd %xmm0, 24(%rdi)
    movsd 272(%rsp), %xmm0
    movsd %xmm0, 32(%rdi)

.Lriemann_ret:
    add $320, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
