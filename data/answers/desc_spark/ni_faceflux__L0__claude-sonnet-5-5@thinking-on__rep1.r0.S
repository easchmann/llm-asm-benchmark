    .text
    .globl ni_faceflux
    .type ni_faceflux, @function

    .equ PREV, 0
    .equ QM, 64
    .equ QP, 128
    .equ TINY, 192
    .equ SD, 200
    .equ SP_, 208
    .equ CV, 216
    .equ HYB, 224
    .equ UL, 232
    .equ UR, 272
    .equ FL, 312
    .equ FR, 352
    .equ US, 392
    .equ SL, 432
    .equ SR, 440
    .equ BND, 448
    .equ FPS, 456
    .equ LP, 464
    .equ RP, 472
    .equ HLL, 480
    .equ CP, 488
    .equ FRAME, 504

/* ---------- flattening: rdi = cell ptr, returns xmm0 ---------- */
.Lflat:
    movsd 88(%rdi),%xmm0
    subsd -24(%rdi),%xmm0
    movsd 144(%rdi),%xmm1
    subsd -80(%rdi),%xmm1
    andpd .Labsmask(%rip),%xmm0
    andpd .Labsmask(%rip),%xmm1
    movsd .Lc1e99(%rip),%xmm2
    maxsd %xmm2,%xmm1
    movapd %xmm0,%xmm3
    divsd %xmm1,%xmm3
    movsd 40(%rdi),%xmm4
    mulsd 32(%rdi),%xmm4
    movapd %xmm0,%xmm5
    divsd %xmm4,%xmm5
    movsd .Lc085(%rip),%xmm6
    subsd %xmm3,%xmm6
    divsd .Lc010(%rip),%xmm6
    minsd .Lone(%rip),%xmm6
    pxor %xmm7,%xmm7
    maxsd %xmm7,%xmm6
    movsd .Lone(%rip),%xmm0
    movsd 64(%rdi),%xmm1
    movsd 8(%rdi),%xmm2
    ucomisd %xmm1,%xmm2
    jbe .Lflat_done
    movsd .Lc075(%rip),%xmm1
    subsd %xmm5,%xmm1
    divsd .Lc050(%rip),%xmm1
    minsd .Lone(%rip),%xmm1
    maxsd %xmm1,%xmm6
    movapd %xmm6,%xmm0
.Lflat_done:
    minsd .Lone(%rip),%xmm0
    ret

/* ---------- reconstruct: rdi=cell ptr, xmm0=f, rsi=qm, rdx=qp ---------- */
.Lrecon:
    mov %rdi,%rcx
    mov $7,%eax
.Lrecon_loop:
    movsd -112(%rcx),%xmm1
    movsd -56(%rcx),%xmm2
    movsd (%rcx),%xmm3
    movsd 56(%rcx),%xmm4
    movsd 112(%rcx),%xmm5
    /* b1 */
    movapd %xmm2,%xmm12
    mulsd .Lc2(%rip),%xmm12
    movapd %xmm1,%xmm6
    subsd %xmm12,%xmm6
    addsd %xmm3,%xmm6
    mulsd %xmm6,%xmm6
    mulsd .LcK(%rip),%xmm6
    movapd %xmm2,%xmm12
    mulsd .Lc4(%rip),%xmm12
    movapd %xmm1,%xmm13
    subsd %xmm12,%xmm13
    movapd %xmm3,%xmm12
    mulsd .Lc3(%rip),%xmm12
    addsd %xmm12,%xmm13
    mulsd %xmm13,%xmm13
    mulsd .Lc025(%rip),%xmm13
    addsd %xmm13,%xmm6
    /* b2 */
    movapd %xmm3,%xmm12
    mulsd .Lc2(%rip),%xmm12
    movapd %xmm2,%xmm7
    subsd %xmm12,%xmm7
    addsd %xmm4,%xmm7
    mulsd %xmm7,%xmm7
    mulsd .LcK(%rip),%xmm7
    movapd %xmm2,%xmm13
    subsd %xmm4,%xmm13
    mulsd %xmm13,%xmm13
    mulsd .Lc025(%rip),%xmm13
    addsd %xmm13,%xmm7
    /* b3 */
    movapd %xmm4,%xmm12
    mulsd .Lc2(%rip),%xmm12
    movapd %xmm3,%xmm8
    subsd %xmm12,%xmm8
    addsd %xmm5,%xmm8
    mulsd %xmm8,%xmm8
    mulsd .LcK(%rip),%xmm8
    movapd %xmm3,%xmm12
    mulsd .Lc3(%rip),%xmm12
    movapd %xmm4,%xmm13
    mulsd .Lc4(%rip),%xmm13
    subsd %xmm13,%xmm12
    addsd %xmm5,%xmm12
    mulsd %xmm12,%xmm12
    mulsd .Lc025(%rip),%xmm12
    addsd %xmm12,%xmm8
    /* tau */
    movapd %xmm6,%xmm9
    subsd %xmm8,%xmm9
    andpd .Labsmask(%rip),%xmm9
    movapd %xmm9,%xmm12
    addsd .Leps(%rip),%xmm6
    divsd %xmm6,%xmm12
    movsd .Lone(%rip),%xmm6
    addsd %xmm12,%xmm6
    movapd %xmm9,%xmm12
    addsd .Leps(%rip),%xmm7
    divsd %xmm7,%xmm12
    movsd .Lone(%rip),%xmm7
    addsd %xmm12,%xmm7
    movapd %xmm9,%xmm12
    addsd .Leps(%rip),%xmm8
    divsd %xmm8,%xmm12
    movsd .Lone(%rip),%xmm8
    addsd %xmm12,%xmm8
    /* up weights */
    movsd .Lc01(%rip),%xmm9
    mulsd %xmm6,%xmm9
    movsd .Lc06(%rip),%xmm10
    mulsd %xmm7,%xmm10
    movsd .Lc03(%rip),%xmm11
    mulsd %xmm8,%xmm11
    movapd %xmm9,%xmm12
    addsd %xmm10,%xmm12
    addsd %xmm11,%xmm12
    divsd %xmm12,%xmm9
    divsd %xmm12,%xmm10
    divsd %xmm12,%xmm11
    /* cp1 */
    movapd %xmm1,%xmm13
    mulsd .Lc2(%rip),%xmm13
    movapd %xmm2,%xmm14
    mulsd .Lc7(%rip),%xmm14
    subsd %xmm14,%xmm13
    movapd %xmm3,%xmm14
    mulsd .Lc11(%rip),%xmm14
    addsd %xmm14,%xmm13
    divsd .Lc6(%rip),%xmm13
    mulsd %xmm9,%xmm13
    /* cp2 */
    movapd %xmm3,%xmm14
    mulsd .Lc5(%rip),%xmm14
    subsd %xmm2,%xmm14
    movapd %xmm4,%xmm15
    mulsd .Lc2(%rip),%xmm15
    addsd %xmm15,%xmm14
    divsd .Lc6(%rip),%xmm14
    mulsd %xmm10,%xmm14
    addsd %xmm14,%xmm13
    /* cp3 */
    movapd %xmm3,%xmm14
    mulsd .Lc2(%rip),%xmm14
    movapd %xmm4,%xmm15
    mulsd .Lc5(%rip),%xmm15
    addsd %xmm15,%xmm14
    subsd %xmm5,%xmm14
    divsd .Lc6(%rip),%xmm14
    mulsd %xmm11,%xmm14
    addsd %xmm14,%xmm13
    movapd %xmm13,%xmm9
    /* um weights */
    movsd .Lc03(%rip),%xmm10
    mulsd %xmm6,%xmm10
    movsd .Lc06(%rip),%xmm11
    mulsd %xmm7,%xmm11
    movsd .Lc01(%rip),%xmm12
    mulsd %xmm8,%xmm12
    movapd %xmm10,%xmm13
    addsd %xmm11,%xmm13
    addsd %xmm12,%xmm13
    divsd %xmm13,%xmm10
    divsd %xmm13,%xmm11
    divsd %xmm13,%xmm12
    /* cm1 */
    movapd %xmm2,%xmm13
    mulsd .Lc5(%rip),%xmm13
    subsd %xmm1,%xmm13
    movapd %xmm3,%xmm14
    mulsd .Lc2(%rip),%xmm14
    addsd %xmm14,%xmm13
    divsd .Lc6(%rip),%xmm13
    mulsd %xmm10,%xmm13
    /* cm2 */
    movapd %xmm2,%xmm14
    mulsd .Lc2(%rip),%xmm14
    movapd %xmm3,%xmm15
    mulsd .Lc5(%rip),%xmm15
    addsd %xmm15,%xmm14
    subsd %xmm4,%xmm14
    divsd .Lc6(%rip),%xmm14
    mulsd %xmm11,%xmm14
    addsd %xmm14,%xmm13
    /* cm3 */
    movapd %xmm3,%xmm14
    mulsd .Lc11(%rip),%xmm14
    movapd %xmm4,%xmm15
    mulsd .Lc7(%rip),%xmm15
    subsd %xmm15,%xmm14
    movapd %xmm5,%xmm15
    mulsd .Lc2(%rip),%xmm15
    addsd %xmm15,%xmm14
    divsd .Lc6(%rip),%xmm14
    mulsd %xmm12,%xmm14
    addsd %xmm14,%xmm13
    movapd %xmm13,%xmm10
    /* blend with flattening */
    movsd .Lone(%rip),%xmm11
    subsd %xmm0,%xmm11
    mulsd %xmm3,%xmm11
    mulsd %xmm0,%xmm10
    addsd %xmm11,%xmm10
    mulsd %xmm0,%xmm9
    addsd %xmm11,%xmm9
    movapd %xmm9,%xmm13
    subsd %xmm3,%xmm13
    movapd %xmm3,%xmm14
    subsd %xmm10,%xmm14
    mulsd %xmm14,%xmm13
    pxor %xmm15,%xmm15
    ucomisd %xmm13,%xmm15
    jb .Lrecon_nomono
    movapd %xmm3,%xmm9
    movapd %xmm3,%xmm10
.Lrecon_nomono:
    movsd %xmm10,(%rsi)
    movsd %xmm9,(%rdx)
    add $8,%rcx
    add $8,%rsi
    add $8,%rdx
    dec %eax
    jnz .Lrecon_loop
    /* clamps */
    movsd SD(%rbp),%xmm1
    movsd SP_(%rbp),%xmm2
    movsd -56(%rsi),%xmm0
    maxsd %xmm1,%xmm0
    movsd %xmm0,-56(%rsi)
    movsd -24(%rsi),%xmm0
    maxsd %xmm2,%xmm0
    movsd %xmm0,-24(%rsi)
    movsd -56(%rdx),%xmm0
    maxsd %xmm1,%xmm0
    movsd %xmm0,-56(%rdx)
    movsd -24(%rdx),%xmm0
    maxsd %xmm2,%xmm0
    movsd %xmm0,-24(%rdx)
    ret

/* ---------- cons: rdi=q, rsi=u out ---------- */
.Lcons:
    movsd (%rdi),%xmm0
    movsd %xmm0,(%rsi)
    movsd 8(%rdi),%xmm1
    movsd 16(%rdi),%xmm2
    movsd 24(%rdi),%xmm3
    movapd %xmm0,%xmm4
    mulsd %xmm1,%xmm4
    movsd %xmm4,8(%rsi)
    movapd %xmm0,%xmm4
    mulsd %xmm2,%xmm4
    movsd %xmm4,16(%rsi)
    movapd %xmm0,%xmm4
    mulsd %xmm3,%xmm4
    movsd %xmm4,24(%rsi)
    movapd %xmm1,%xmm4
    mulsd %xmm1,%xmm4
    movapd %xmm2,%xmm5
    mulsd %xmm2,%xmm5
    addsd %xmm5,%xmm4
    movapd %xmm3,%xmm5
    mulsd %xmm3,%xmm5
    addsd %xmm5,%xmm4
    mulsd .Lhalf(%rip),%xmm0
    mulsd %xmm4,%xmm0
    addsd 48(%rdi),%xmm0
    movsd %xmm0,32(%rsi)
    ret

/* ---------- phys: rdi=q, rsi=u, rdx=f out ---------- */
.Lphys:
    movsd 8(%rdi),%xmm0
    movsd (%rsi),%xmm1
    mulsd %xmm0,%xmm1
    movsd %xmm1,(%rdx)
    movsd 8(%rsi),%xmm1
    mulsd %xmm0,%xmm1
    addsd 32(%rdi),%xmm1
    movsd %xmm1,8(%rdx)
    movsd 16(%rsi),%xmm1
    mulsd %xmm0,%xmm1
    movsd %xmm1,16(%rdx)
    movsd 24(%rsi),%xmm1
    mulsd %xmm0,%xmm1
    movsd %xmm1,24(%rdx)
    movsd 32(%rsi),%xmm1
    addsd 32(%rdi),%xmm1
    mulsd %xmm0,%xmm1
    movsd %xmm1,32(%rdx)
    ret

/* ---------- star: rdi=q, rsi=u, xmm0=bound, xmm1=contact, xmm2=pstar ---------- */
.Lstar:
    movsd 8(%rdi),%xmm4
    movapd %xmm0,%xmm3
    subsd %xmm4,%xmm3
    movapd %xmm0,%xmm5
    subsd %xmm1,%xmm5
    movsd (%rdi),%xmm6
    mulsd %xmm3,%xmm6
    divsd %xmm5,%xmm6
    movsd %xmm6,US(%rbp)
    mulsd %xmm1,%xmm6
    movsd %xmm6,US+8(%rbp)
    movsd 16(%rsi),%xmm6
    mulsd %xmm3,%xmm6
    divsd %xmm5,%xmm6
    movsd %xmm6,US+16(%rbp)
    movsd 24(%rsi),%xmm6
    mulsd %xmm3,%xmm6
    divsd %xmm5,%xmm6
    movsd %xmm6,US+24(%rbp)
    movsd 32(%rsi),%xmm6
    mulsd %xmm3,%xmm6
    movapd %xmm2,%xmm7
    mulsd %xmm1,%xmm7
    addsd %xmm7,%xmm6
    movsd 32(%rdi),%xmm7
    mulsd %xmm4,%xmm7
    subsd %xmm7,%xmm6
    divsd %xmm5,%xmm6
    movsd %xmm6,US+32(%rbp)
    ret

/* ---------- riemann: rdi=L, rsi=R, rdx=hll, rcx=F ---------- */
.Lriemann:
    mov %rdi,LP(%rbp)
    mov %rsi,RP(%rbp)
    mov %rdx,HLL(%rbp)
    mov %rcx,FPS(%rbp)
    movsd (%rdi),%xmm0
    minsd (%rsi),%xmm0
    minsd 32(%rdi),%xmm0
    minsd 32(%rsi),%xmm0
    movsd TINY(%rbp),%xmm1
    ucomisd %xmm0,%xmm1
    jbe .Lr_ok
    pxor %xmm0,%xmm0
    movsd %xmm0,(%rcx)
    movsd %xmm0,8(%rcx)
    movsd %xmm0,16(%rcx)
    movsd %xmm0,24(%rcx)
    movsd %xmm0,32(%rcx)
    ret
.Lr_ok:
    movsd 40(%rdi),%xmm0
    mulsd 32(%rdi),%xmm0
    divsd (%rdi),%xmm0
    sqrtsd %xmm0,%xmm0
    movsd 40(%rsi),%xmm1
    mulsd 32(%rsi),%xmm1
    divsd (%rsi),%xmm1
    sqrtsd %xmm1,%xmm1
    movsd 8(%rdi),%xmm2
    subsd %xmm0,%xmm2
    movsd 8(%rsi),%xmm3
    subsd %xmm1,%xmm3
    minsd %xmm3,%xmm2
    movsd %xmm2,SL(%rbp)
    movsd 8(%rdi),%xmm3
    addsd %xmm0,%xmm3
    movsd 8(%rsi),%xmm4
    addsd %xmm1,%xmm4
    maxsd %xmm4,%xmm3
    movsd %xmm3,SR(%rbp)
    mov LP(%rbp),%rdi
    lea UL(%rbp),%rsi
    call .Lcons
    mov RP(%rbp),%rdi
    lea UR(%rbp),%rsi
    call .Lcons
    mov LP(%rbp),%rdi
    lea UL(%rbp),%rsi
    lea FL(%rbp),%rdx
    call .Lphys
    mov RP(%rbp),%rdi
    lea UR(%rbp),%rsi
    lea FR(%rbp),%rdx
    call .Lphys
    cmpq $0,HLL(%rbp)
    je .Lr_exact
    movsd SL(%rbp),%xmm0
    pxor %xmm1,%xmm1
    ucomisd %xmm1,%xmm0
    ja .Lcopy_fl
    movsd SR(%rbp),%xmm0
    ucomisd %xmm0,%xmm1
    ja .Lcopy_fr
    movsd SR(%rbp),%xmm5
    movsd SL(%rbp),%xmm6
    movapd %xmm5,%xmm7
    subsd %xmm6,%xmm7
    movapd %xmm5,%xmm4
    mulsd %xmm6,%xmm4
    mov FPS(%rbp),%rax
    xor %ecx,%ecx
.Lr_hll_loop:
    movsd FL(%rbp,%rcx,8),%xmm0
    mulsd %xmm5,%xmm0
    movsd FR(%rbp,%rcx,8),%xmm1
    mulsd %xmm6,%xmm1
    subsd %xmm1,%xmm0
    movsd UR(%rbp,%rcx,8),%xmm2
    subsd UL(%rbp,%rcx,8),%xmm2
    mulsd %xmm4,%xmm2
    addsd %xmm2,%xmm0
    divsd %xmm7,%xmm0
    movsd %xmm0,(%rax,%rcx,8)
    inc %rcx
    cmp $5,%rcx
    jb .Lr_hll_loop
    ret
.Lr_exact:
    movsd SL(%rbp),%xmm0
    pxor %xmm1,%xmm1
    ucomisd %xmm1,%xmm0
    jae .Lcopy_fl
    movsd SR(%rbp),%xmm0
    ucomisd %xmm0,%xmm1
    ja .Lcopy_fr
    mov LP(%rbp),%rdi
    mov RP(%rbp),%rsi
    movsd SL(%rbp),%xmm0
    subsd 8(%rdi),%xmm0
    mulsd (%rdi),%xmm0
    movsd SR(%rbp),%xmm1
    subsd 8(%rsi),%xmm1
    mulsd (%rsi),%xmm1
    movapd %xmm1,%xmm2
    mulsd 8(%rsi),%xmm2
    movapd %xmm0,%xmm3
    mulsd 8(%rdi),%xmm3
    subsd %xmm3,%xmm2
    addsd 32(%rdi),%xmm2
    subsd 32(%rsi),%xmm2
    movapd %xmm1,%xmm3
    subsd %xmm0,%xmm3
    divsd %xmm3,%xmm2
    movapd %xmm2,%xmm3
    subsd 8(%rdi),%xmm3
    mulsd %xmm0,%xmm3
    addsd 32(%rdi),%xmm3
    pxor %xmm4,%xmm4
    ucomisd %xmm4,%xmm2
    jae .Lr_left
    mov %rsi,%rdi
    lea UR(%rbp),%rsi
    lea FR(%rbp),%rdx
    movsd SR(%rbp),%xmm0
    jmp .Lr_common
.Lr_left:
    lea UL(%rbp),%rsi
    lea FL(%rbp),%rdx
    movsd SL(%rbp),%xmm0
.Lr_common:
    movsd %xmm0,BND(%rbp)
    movapd %xmm2,%xmm1
    movapd %xmm3,%xmm2
    call .Lstar
    mov FPS(%rbp),%rax
    movsd BND(%rbp),%xmm2
    xor %ecx,%ecx
.Lr_star_loop:
    movsd US(%rbp,%rcx,8),%xmm0
    subsd (%rsi,%rcx,8),%xmm0
    mulsd %xmm2,%xmm0
    movsd (%rdx,%rcx,8),%xmm1
    addsd %xmm0,%xmm1
    movsd %xmm1,(%rax,%rcx,8)
    inc %rcx
    cmp $5,%rcx
    jb .Lr_star_loop
    ret
.Lcopy_fl:
    lea FL(%rbp),%rdx
    jmp .Lcopy
.Lcopy_fr:
    lea FR(%rbp),%rdx
.Lcopy:
    mov FPS(%rbp),%rax
    xor %ecx,%ecx
.Lcopy_loop:
    movsd (%rdx,%rcx,8),%xmm0
    movsd %xmm0,(%rax,%rcx,8)
    inc %rcx
    cmp $5,%rcx
    jb .Lcopy_loop
    ret

/* ---------- main ---------- */
ni_faceflux:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $FRAME,%rsp
    mov %rsp,%rbp
    movsd %xmm0,TINY(%rbp)
    movsd %xmm1,SD(%rbp)
    movsd %xmm2,SP_(%rbp)
    movsd %xmm3,CV(%rbp)
    mov %rcx,HYB(%rbp)
    mov %rdi,%r12
    mov %rsi,%r13
    mov %rdx,%r14
    mov %r8,%r15
    mov $-1,%rbx
.Lmain_top:
    cmp %r12,%rbx
    jg .Lmain_done
    lea 3(%rbx),%rax
    imul $56,%rax,%rax
    lea (%r13,%rax),%rdi
    mov %rdi,CP(%rbp)
    call .Lflat
    mov CP(%rbp),%rdi
    lea QM(%rbp),%rsi
    lea QP(%rbp),%rdx
    call .Lrecon
    test %rbx,%rbx
    js .Lmain_copy
    lea (%rbx,%rbx,4),%rax
    lea (%r15,%rax,8),%rcx
    xor %edx,%edx
    cmpq $0,HYB(%rbp)
    je .Lmain_hll_set
    cmpq $0,(%r14,%rbx,8)
    jne .Lmain_hll_yes
    cmpq $0,8(%r14,%rbx,8)
    je .Lmain_hll_set
.Lmain_hll_yes:
    mov $1,%edx
.Lmain_hll_set:
    lea PREV(%rbp),%rdi
    lea QM(%rbp),%rsi
    call .Lriemann
    movsd CV(%rbp),%xmm0
    pxor %xmm1,%xmm1
    ucomisd %xmm1,%xmm0
    jne .Lmain_visc
    jp .Lmain_visc
    jmp .Lmain_copy
.Lmain_visc:
    mov CP(%rbp),%rdi
    sub $56,%rdi
    lea UL(%rbp),%rsi
    call .Lcons
    mov CP(%rbp),%rdi
    lea UR(%rbp),%rsi
    call .Lcons
    mov CP(%rbp),%rax
    movsd -48(%rax),%xmm0
    subsd 8(%rax),%xmm0
    pxor %xmm2,%xmm2
    maxsd %xmm2,%xmm0
    movsd CV(%rbp),%xmm1
    mulsd %xmm0,%xmm1
    lea (%rbx,%rbx,4),%rax
    lea (%r15,%rax,8),%rax
    xor %ecx,%ecx
.Lmain_visc_loop:
    movsd UL(%rbp,%rcx,8),%xmm0
    subsd UR(%rbp,%rcx,8),%xmm0
    mulsd %xmm1,%xmm0
    addsd (%rax,%rcx,8),%xmm0
    movsd %xmm0,(%rax,%rcx,8)
    inc %rcx
    cmp $5,%rcx
    jb .Lmain_visc_loop
.Lmain_copy:
    xor %ecx,%ecx
.Lmain_copy_loop:
    movsd QP(%rbp,%rcx,8),%xmm0
    movsd %xmm0,PREV(%rbp,%rcx,8)
    inc %rcx
    cmp $7,%rcx
    jb .Lmain_copy_loop
    inc %rbx
    jmp .Lmain_top
.Lmain_done:
    add $FRAME,%rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
    .size ni_faceflux, .-ni_faceflux

    .section .rodata
    .p2align 4
.Labsmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
    .p2align 3
.Lone:   .double 1.0
.Lhalf:  .double 0.5
.Lc2:    .double 2.0
.Lc3:    .double 3.0
.Lc4:    .double 4.0
.Lc5:    .double 5.0
.Lc6:    .double 6.0
.Lc7:    .double 7.0
.Lc11:   .double 11.0
.LcK:    .double 1.08333333333333333333333
.Lc025:  .double 0.25
.Leps:   .double 1e-36
.Lc01:   .double 0.1
.Lc06:   .double 0.6
.Lc03:   .double 0.3
.Lc1e99: .double 1e-99
.Lc085:  .double 0.85
.Lc010:  .double 0.10
.Lc075:  .double 0.75
.Lc050:  .double 0.50

    .section .note.GNU-stack,"",@progbits
